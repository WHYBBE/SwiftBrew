import Foundation

actor BrewService {
    static let shared = BrewService()

    private let brewPath = "/opt/homebrew/bin/brew"
    private let cellarPath = "/opt/homebrew/Cellar"
    private let caskroomPath = "/opt/homebrew/Caskroom"

    private var cachedPackages: [BrewPackage]?
    private var cacheDate: Date?
    private let cacheTTL: TimeInterval = 120

    private var runningProcesses: [String: Process] = [:]
    private var processCounter = 0

    private func nextProcessID(_ prefix: String) -> String {
        processCounter += 1
        return "\(prefix)-\(processCounter)"
    }

    /// Environment for brew subprocesses: proxy + PATH/HOME so GUI launches work.
    private func processEnvironment(proxySettings: ProxySettings) -> [String: String] {
        var env = proxySettings.environmentVariables()

        let brewBin = "/opt/homebrew/bin"
        let existingPath = env["PATH"] ?? "/usr/bin:/bin:/usr/sbin:/sbin"
        let parts = existingPath.split(separator: ":").map(String.init)
        if !parts.contains(brewBin) {
            env["PATH"] = brewBin + ":" + existingPath
        }

        if env["HOME"] == nil || env["HOME"]?.isEmpty == true {
            env["HOME"] = NSHomeDirectory()
        }
        if env["USER"] == nil || env["USER"]?.isEmpty == true {
            env["USER"] = NSUserName()
        }
        if env["LANG"] == nil {
            env["LANG"] = "en_US.UTF-8"
        }
        if env["LC_ALL"] == nil {
            env["LC_ALL"] = "en_US.UTF-8"
        }

        return env
    }

    private func createProcess(_ arguments: [String], proxySettings: ProxySettings) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: brewPath)
        process.arguments = arguments
        process.environment = processEnvironment(proxySettings: proxySettings)
        return process
    }

    private static func isCancelledExit(status: Int32, reason: Process.TerminationReason) -> Bool {
        status == 15 || status == SIGTERM || reason == .uncaughtSignal
    }

    /// Run brew and collect full stdout. Does not block the actor while waiting.
    private func runProcess(
        _ arguments: [String],
        proxySettings: ProxySettings,
        taskID: String? = nil,
        allowNonZeroExit: Bool = false
    ) async throws -> String {
        let process = createProcess(arguments, proxySettings: proxySettings)
        let id = taskID ?? nextProcessID("run")
        runningProcesses[id] = process

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        do {
            try process.run()
        } catch {
            runningProcesses.removeValue(forKey: id)
            throw error
        }

        let result: (out: Data, err: Data, status: Int32, reason: Process.TerminationReason) =
            await withCheckedContinuation { continuation in
                DispatchQueue.global(qos: .userInitiated).async {
                    let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
                    let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
                    process.waitUntilExit()
                    continuation.resume(returning: (
                        outData,
                        errData,
                        process.terminationStatus,
                        process.terminationReason
                    ))
                }
            }

        runningProcesses.removeValue(forKey: id)

        if result.status != 0 {
            if Self.isCancelledExit(status: result.status, reason: result.reason) {
                throw BrewError.cancelled
            }
            if !allowNonZeroExit {
                let errMsg = String(data: result.err, encoding: .utf8) ?? ""
                throw BrewError.executionFailed(errMsg)
            }
        }

        let out = String(data: result.out, encoding: .utf8) ?? ""
        if allowNonZeroExit, result.status != 0 {
            let err = String(data: result.err, encoding: .utf8) ?? ""
            return out + err
        }
        return out
    }

    typealias OutputStream = AsyncThrowingStream<String, Error>

    /// Streaming brew output. Process is registered on the actor before `run()` to avoid cancel races.
    private func streamOutput(
        arguments: [String],
        proxySettings: ProxySettings,
        taskPrefix: String,
        allowNonZeroExit: Bool = false
    ) -> OutputStream {
        AsyncThrowingStream { continuation in
            // Run setup on the actor so registration is synchronous with process creation.
            Task {
                let process = self.createProcess(arguments, proxySettings: proxySettings)
                let processID = self.nextProcessID(taskPrefix)
                let outPipe = Pipe()
                let errPipe = Pipe()
                process.standardOutput = outPipe
                process.standardError = errPipe

                self.runningProcesses[processID] = process

                continuation.onTermination = { @Sendable _ in
                    if process.isRunning {
                        process.terminate()
                    }
                }

                let outFH = outPipe.fileHandleForReading
                let errFH = errPipe.fileHandleForReading
                let errLock = NSLock()
                let errBox = StringBox()

                outFH.readabilityHandler = { handle in
                    let data = handle.availableData
                    if data.isEmpty {
                        outFH.readabilityHandler = nil
                        return
                    }
                    if let text = String(data: data, encoding: .utf8) {
                        continuation.yield(text)
                    }
                }

                errFH.readabilityHandler = { handle in
                    let data = handle.availableData
                    if data.isEmpty {
                        errFH.readabilityHandler = nil
                        return
                    }
                    if let text = String(data: data, encoding: .utf8) {
                        errLock.lock()
                        errBox.value += text
                        errLock.unlock()
                        continuation.yield(text)
                    }
                }

                do {
                    try process.run()
                } catch {
                    self.runningProcesses.removeValue(forKey: processID)
                    continuation.finish(throwing: error)
                    return
                }

                // Wait off the actor
                await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                    DispatchQueue.global(qos: .userInitiated).async {
                        process.waitUntilExit()
                        cont.resume()
                    }
                }

                outFH.readabilityHandler = nil
                errFH.readabilityHandler = nil

                let remainingOut = outFH.readDataToEndOfFile()
                if let text = String(data: remainingOut, encoding: .utf8), !text.isEmpty {
                    continuation.yield(text)
                }

                let remainingErr = errFH.readDataToEndOfFile()
                if let text = String(data: remainingErr, encoding: .utf8), !text.isEmpty {
                    // Handlers already cleared; single-threaded append is safe.
                    errBox.value += text
                    continuation.yield(text)
                }

                self.runningProcesses.removeValue(forKey: processID)

                let status = process.terminationStatus
                let reason = process.terminationReason

                if status != 0 {
                    if Self.isCancelledExit(status: status, reason: reason) {
                        continuation.finish(throwing: BrewError.cancelled)
                    } else if allowNonZeroExit {
                        continuation.finish()
                    } else {
                        continuation.finish(throwing: BrewError.executionFailed(errBox.value))
                    }
                } else {
                    continuation.finish()
                }
            }
        }
    }

    func cancelAll() {
        for (_, process) in runningProcesses {
            if process.isRunning {
                process.terminate()
            }
        }
        runningProcesses.removeAll()
    }

    // MARK: - Cache

    func invalidateCache() {
        cachedPackages = nil
        cacheDate = nil
    }

    private func isCacheValid() -> Bool {
        guard let cacheDate, cachedPackages != nil else { return false }
        return Date().timeIntervalSince(cacheDate) < cacheTTL
    }

    /// Merge `brew outdated` into installed list (best-effort).
    private func mergeOutdatedMarkers(
        _ packages: [BrewPackage],
        proxySettings: ProxySettings
    ) async -> [BrewPackage] {
        guard let outdated = try? await getOutdatedPackages(proxySettings: proxySettings) else {
            return packages
        }
        var map: [String: OutdatedPackage] = [:]
        for o in outdated {
            map[o.id] = o
        }
        return packages.map { pkg in
            guard let o = map[pkg.id] else { return pkg }
            return pkg.withOutdated(
                true,
                installedVersion: o.installedVersion,
                latestVersion: o.latestVersion
            )
        }
    }

    /// Returns installed packages, using a short-lived cache unless `force` is true.
    func getInstalledPackages(proxySettings: ProxySettings, mode: ListMode, force: Bool = false) async throws -> [BrewPackage] {
        if !force, isCacheValid(), let cached = cachedPackages {
            return cached
        }

        var packages: [BrewPackage]
        switch mode {
        case .fast:
            packages = getInstalledPackagesFast()
        case .precise:
            packages = try await loadInstalledPackagesViaBrew(proxySettings: proxySettings)
        }

        packages = await mergeOutdatedMarkers(packages, proxySettings: proxySettings)
        cachedPackages = packages
        cacheDate = Date()
        return packages
    }

    nonisolated func getInstalledPackagesFast(proxySettings: ProxySettings = ProxySettings()) -> [BrewPackage] {
        getInstalledPackagesFast()
    }

    nonisolated private func getInstalledPackagesFast() -> [BrewPackage] {
        let fm = FileManager.default
        var packages: [BrewPackage] = []

        if let cellarContents = try? fm.contentsOfDirectory(atPath: cellarPath) {
            for name in cellarContents {
                guard !name.hasPrefix(".") else { continue }
                let rackPath = cellarPath + "/" + name
                var isDir: ObjCBool = false
                guard fm.fileExists(atPath: rackPath, isDirectory: &isDir), isDir.boolValue else { continue }

                let attrs = try? fm.attributesOfItem(atPath: rackPath)
                let isSymlink = (attrs?[.type] as? FileAttributeType) == .typeSymbolicLink
                guard !isSymlink else { continue }

                guard let subDirs = try? fm.contentsOfDirectory(atPath: rackPath), !subDirs.isEmpty else { continue }

                let versions = subDirs.filter { !$0.hasPrefix(".") }.sorted()
                guard !versions.isEmpty else { continue }

                packages.append(BrewPackage(
                    name: name, fullName: name, desc: nil, homepage: nil,
                    installedVersion: versions.joined(separator: " "), latestVersion: nil,
                    isOutdated: false, isInstalled: true, isCask: false
                ))
            }
        }

        if let caskroomContents = try? fm.contentsOfDirectory(atPath: caskroomPath) {
            for name in caskroomContents {
                let pkgPath = caskroomPath + "/" + name
                var isDir: ObjCBool = false

                var resolvedPath = pkgPath
                let attrs = try? fm.attributesOfItem(atPath: pkgPath)
                let isSymlink = (attrs?[.type] as? FileAttributeType) == .typeSymbolicLink
                if isSymlink, let dest = try? fm.destinationOfSymbolicLink(atPath: pkgPath) {
                    resolvedPath = dest.hasPrefix("/")
                        ? dest
                        : ((pkgPath as NSString).deletingLastPathComponent as NSString).appendingPathComponent(dest)
                }

                guard fm.fileExists(atPath: resolvedPath, isDirectory: &isDir), isDir.boolValue else { continue }

                let caskName = (resolvedPath as NSString).lastPathComponent
                let subDirs = (try? fm.contentsOfDirectory(atPath: resolvedPath)) ?? []
                let version = subDirs.filter { !$0.hasPrefix(".") }.sorted().first

                packages.append(BrewPackage(
                    name: caskName, fullName: caskName, desc: nil, homepage: nil,
                    installedVersion: version, latestVersion: nil,
                    isOutdated: false, isInstalled: true, isCask: true
                ))
            }
        }

        return packages
    }

    private func loadInstalledPackagesViaBrew(proxySettings: ProxySettings) async throws -> [BrewPackage] {
        async let formulaeOutput = runProcess(
            ["list", "--formula", "--versions"],
            proxySettings: proxySettings,
            taskID: nextProcessID("list_f")
        )
        async let casksOutput = runProcess(
            ["list", "--cask", "--versions"],
            proxySettings: proxySettings,
            taskID: nextProcessID("list_c")
        )

        let (formulae, casks) = try await (formulaeOutput, casksOutput)

        var packages: [BrewPackage] = []

        for line in formulae.components(separatedBy: .newlines).filter({ !$0.isEmpty }) {
            let parts = line.components(separatedBy: .whitespaces)
            guard let name = parts.first, parts.count >= 2 else { continue }
            let version = parts.dropFirst().joined(separator: " ")
            packages.append(BrewPackage(
                name: name, fullName: name, desc: nil, homepage: nil,
                installedVersion: version, latestVersion: nil,
                isOutdated: false, isInstalled: true, isCask: false
            ))
        }

        for line in casks.components(separatedBy: .newlines).filter({ !$0.isEmpty }) {
            let parts = line.components(separatedBy: .whitespaces)
            guard let name = parts.first, parts.count >= 2 else { continue }
            let version = parts.dropFirst().joined(separator: " ")
            packages.append(BrewPackage(
                name: name, fullName: name, desc: nil, homepage: nil,
                installedVersion: version, latestVersion: nil,
                isOutdated: false, isInstalled: true, isCask: true
            ))
        }

        return packages
    }

    func getInstalledPackagesViaBrew(proxySettings: ProxySettings) async throws -> [BrewPackage] {
        if isCacheValid(), let cached = cachedPackages {
            return cached
        }
        var packages = try await loadInstalledPackagesViaBrew(proxySettings: proxySettings)
        packages = await mergeOutdatedMarkers(packages, proxySettings: proxySettings)
        cachedPackages = packages
        cacheDate = Date()
        return packages
    }

    func enrichPackageDetails(_ name: String, isCask: Bool, proxySettings: ProxySettings) async throws -> BrewPackage? {
        let output = try await runProcess(
            ["info", "--json=v2", name],
            proxySettings: proxySettings,
            taskID: nextProcessID("enrich")
        )

        guard let data = output.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        if !isCask, let formulae = json["formulae"] as? [[String: Any]], let f = formulae.first {
            let name = f["name"] as? String ?? ""
            let fullName = f["full_name"] as? String ?? name
            let desc = f["desc"] as? String
            let homepage = f["homepage"] as? String
            let tap = f["tap"] as? String
            let license = f["license"] as? String
            let versions = f["versions"] as? [String: Any]
            let stable = versions?["stable"] as? String
            let installed = f["installed"] as? [[String: Any]]
            let installedVersion = installed?.first?["version"] as? String
            let deps = (f["dependencies"] as? [String]) ?? []
            let buildDeps = (f["build_dependencies"] as? [String]) ?? []
            let aliases = (f["aliases"] as? [String]) ?? []
            let kegOnly = f["keg_only"] as? Bool ?? false
            let outdated = f["outdated"] as? Bool ?? (installedVersion != nil && installedVersion != stable)

            return BrewPackage(
                name: name, fullName: fullName, desc: desc, homepage: homepage,
                installedVersion: installedVersion, latestVersion: stable,
                isOutdated: outdated, isInstalled: installed != nil && !(installed?.isEmpty ?? true), isCask: false,
                tap: tap, license: license, dependencies: deps,
                buildDependencies: buildDeps, aliases: aliases, kegOnly: kegOnly
            )
        }

        if isCask, let casks = json["casks"] as? [[String: Any]], let c = casks.first {
            let name = c["token"] as? String ?? ""
            let fullName = c["full_token"] as? String ?? name
            let desc = c["desc"] as? String
            let homepage = c["homepage"] as? String
            let tap = c["tap"] as? String
            let version = c["version"] as? String
            let appName = (c["name"] as? [String])?.first
            let outdated = c["outdated"] as? Bool ?? false
            let installed = c["installed"] as? String

            return BrewPackage(
                name: name, fullName: fullName, desc: desc, homepage: homepage,
                installedVersion: installed ?? version, latestVersion: version,
                isOutdated: outdated, isInstalled: installed != nil || version != nil, isCask: true,
                tap: tap, aliases: appName.map { [$0] } ?? []
            )
        }

        return nil
    }

    func searchPackages(query: String, proxySettings: ProxySettings) async throws -> [BrewPackage] {
        let output = try await runProcess(
            ["search", "--json=v2", query],
            proxySettings: proxySettings,
            taskID: nextProcessID("search")
        )

        guard let data = output.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw BrewError.parseError
        }

        var packages: [BrewPackage] = []

        if let formulae = json["formulae"] as? [[String: Any]] {
            for f in formulae {
                let name = f["name"] as? String ?? ""
                let fullName = f["full_name"] as? String ?? name
                let desc = f["desc"] as? String
                let homepage = f["homepage"] as? String
                let versions = f["versions"] as? [String: Any]
                let stable = versions?["stable"] as? String

                packages.append(BrewPackage(
                    name: name, fullName: fullName, desc: desc, homepage: homepage,
                    installedVersion: nil, latestVersion: stable,
                    isOutdated: false, isInstalled: false, isCask: false
                ))
            }
        }

        if let casks = json["casks"] as? [[String: Any]] {
            for c in casks {
                let name = c["token"] as? String ?? ""
                let fullName = (c["full_token"] as? String) ?? (c["full_name"] as? String) ?? name
                let desc = c["desc"] as? String
                let homepage = c["homepage"] as? String
                let version = c["version"] as? String

                packages.append(BrewPackage(
                    name: name, fullName: fullName, desc: desc, homepage: homepage,
                    installedVersion: nil, latestVersion: version,
                    isOutdated: false, isInstalled: false, isCask: true
                ))
            }
        }

        return packages
    }

    nonisolated func installStreaming(name: String, isCask: Bool, proxySettings: ProxySettings) -> OutputStream {
        var args = ["install"]
        if isCask { args.append("--cask") }
        args.append(name)
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "install")
    }

    nonisolated func uninstallStreaming(name: String, isCask: Bool, proxySettings: ProxySettings) -> OutputStream {
        var args = ["uninstall"]
        if isCask { args.append("--cask") }
        args.append(name)
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "uninstall")
    }

    nonisolated func upgradeStreaming(name: String, proxySettings: ProxySettings) -> OutputStream {
        streamViaShared(arguments: ["upgrade", name], proxySettings: proxySettings, taskPrefix: "upgrade")
    }

    nonisolated func updateBrewStreaming(proxySettings: ProxySettings, verbose: Bool = false) -> OutputStream {
        var args = ["update"]
        if verbose { args.append("-v") }
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "update")
    }

    nonisolated func upgradeAllStreaming(proxySettings: ProxySettings, greedy: Bool = false, verbose: Bool = false) -> OutputStream {
        var args = ["upgrade"]
        if greedy { args.append("--greedy") }
        if verbose { args.append("-v") }
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "upgrade_all")
    }

    nonisolated func upgradeSelectedStreaming(names: [String], greedy: Bool = false, verbose: Bool = false, proxySettings: ProxySettings) -> OutputStream {
        var args = ["upgrade"]
        if greedy { args.append("--greedy") }
        if verbose { args.append("-v") }
        args.append(contentsOf: names)
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "upgrade_sel")
    }

    /// Doctor often exits non-zero when issues are found; still treat as success for the UI stream.
    nonisolated func doctorStreaming(proxySettings: ProxySettings, verbose: Bool = false) -> OutputStream {
        var args = ["doctor"]
        if verbose { args.append("-v") }
        return streamViaShared(
            arguments: args,
            proxySettings: proxySettings,
            taskPrefix: "doctor",
            allowNonZeroExit: true
        )
    }

    nonisolated private func streamViaShared(
        arguments: [String],
        proxySettings: ProxySettings,
        taskPrefix: String,
        allowNonZeroExit: Bool = false
    ) -> OutputStream {
        AsyncThrowingStream { continuation in
            Task {
                let stream = await BrewService.shared.streamOutput(
                    arguments: arguments,
                    proxySettings: proxySettings,
                    taskPrefix: taskPrefix,
                    allowNonZeroExit: allowNonZeroExit
                )
                do {
                    for try await chunk in stream {
                        continuation.yield(chunk)
                    }
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
        }
    }

    func getOutdatedPackages(proxySettings: ProxySettings, greedy: Bool = false) async throws -> [OutdatedPackage] {
        var args = ["outdated", "--json=v2"]
        if greedy { args.append("--greedy") }
        let output = try await runProcess(args, proxySettings: proxySettings, taskID: nextProcessID("outdated"))

        guard let data = output.data(using: .utf8),
              let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw BrewError.parseError
        }

        var packages: [OutdatedPackage] = []

        if let formulae = json["formulae"] as? [[String: Any]] {
            for f in formulae {
                let name = f["name"] as? String ?? ""
                let installedVersions = f["installed_versions"] as? [String] ?? []
                let currentVersion = f["current_version"] as? String ?? ""
                let pinned = f["pinned"] as? Bool ?? false
                packages.append(OutdatedPackage(
                    name: name,
                    installedVersion: installedVersions.first ?? currentVersion,
                    latestVersion: currentVersion,
                    isCask: false,
                    pinned: pinned
                ))
            }
        }

        if let casks = json["casks"] as? [[String: Any]] {
            for c in casks {
                let name = c["name"] as? String ?? ""
                let installedVersions = c["installed_versions"] as? [String] ?? []
                let currentVersion = c["current_version"] as? String ?? ""
                packages.append(OutdatedPackage(
                    name: name,
                    installedVersion: installedVersions.first ?? currentVersion,
                    latestVersion: currentVersion,
                    isCask: true,
                    pinned: false
                ))
            }
        }

        return packages
    }

    func getDependencyGraph(proxySettings: ProxySettings) async throws -> [DependencyNode] {
        async let formulaDepsOutput = runProcess(
            ["deps", "--1", "--installed", "--formula"],
            proxySettings: proxySettings,
            taskID: nextProcessID("deps_f")
        )
        async let caskDepsOutput = runProcess(
            ["deps", "--1", "--installed", "--cask"],
            proxySettings: proxySettings,
            taskID: nextProcessID("deps_c")
        )

        let packages: [BrewPackage]
        if isCacheValid(), let cached = cachedPackages {
            packages = cached
        } else {
            packages = getInstalledPackagesFast()
            cachedPackages = packages
            cacheDate = Date()
        }

        let (formulaDepsRaw, caskDepsRaw) = try await (formulaDepsOutput, caskDepsOutput)

        var depMap: [String: [String]] = [:]

        for line in formulaDepsRaw.components(separatedBy: .newlines).filter({ !$0.isEmpty }) {
            let parts = line.components(separatedBy: ":")
            guard parts.count == 2 else { continue }
            let pkg = parts[0].trimmingCharacters(in: .whitespaces)
            let deps = parts[1].components(separatedBy: .whitespaces).filter({ !$0.isEmpty })
            depMap[pkg] = deps
        }

        for line in caskDepsRaw.components(separatedBy: .newlines).filter({ !$0.isEmpty }) {
            let parts = line.components(separatedBy: ":")
            guard parts.count == 2 else { continue }
            let pkg = parts[0].trimmingCharacters(in: .whitespaces)
            let deps = parts[1].components(separatedBy: .whitespaces).filter({ !$0.isEmpty })
            depMap[pkg] = deps
        }

        let installedNames = Set(packages.map(\.name))
        let isCaskMap: [String: Bool] = Dictionary(uniqueKeysWithValues: packages.map { ($0.name, $0.isCask) })
        let versionMap: [String: String] = Dictionary(uniqueKeysWithValues: packages.compactMap { pkg in
            pkg.installedVersion.map { (pkg.name, $0) }
        })

        func buildNode(name: String, path: [String]) -> DependencyNode {
            let pathKey = (path + [name]).joined(separator: ">")
            if path.contains(name) {
                return DependencyNode(
                    id: pathKey,
                    name: name,
                    isCask: isCaskMap[name] ?? false,
                    version: versionMap[name],
                    children: [],
                    systemDependencies: []
                )
            }

            let nextPath = path + [name]
            let deps = depMap[name] ?? []
            let childDeps = deps.filter { installedNames.contains($0) }
            let systemDeps = deps.filter { !installedNames.contains($0) }
            let children = childDeps.map { buildNode(name: $0, path: nextPath) }

            return DependencyNode(
                id: pathKey,
                name: name,
                isCask: isCaskMap[name] ?? false,
                version: versionMap[name],
                children: children,
                systemDependencies: systemDeps
            )
        }

        let sortedPackages = packages.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return sortedPackages.map { pkg in
            buildNode(name: pkg.name, path: [])
        }
    }
}

// MARK: - Helpers

private final class StringBox: @unchecked Sendable {
    var value = ""
}

enum BrewError: LocalizedError {
    case executionFailed(String)
    case parseError
    case brewNotFound
    case cancelled

    var errorDescription: String? {
        switch self {
        case .executionFailed(let msg): return "Brew command failed: \(msg)"
        case .parseError: return "Failed to parse brew output"
        case .brewNotFound: return "Homebrew not found"
        case .cancelled: return "Operation cancelled"
        }
    }
}
