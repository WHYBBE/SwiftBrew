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

    private func createProcess(_ arguments: [String], proxySettings: ProxySettings) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: brewPath)
        process.arguments = arguments
        process.environment = proxySettings.environmentVariables()
        return process
    }

    private func runProcess(_ arguments: [String], proxySettings: ProxySettings, taskID: String? = nil) async throws -> String {
        let process = createProcess(arguments, proxySettings: proxySettings)
        let id = taskID ?? nextProcessID("run")
        runningProcesses[id] = process
        defer { runningProcesses.removeValue(forKey: id) }

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        try process.run()

        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            // Interrupted / terminated by cancel
            if process.terminationStatus == 15 || process.terminationReason == .uncaughtSignal {
                throw BrewError.cancelled
            }
            let errMsg = String(data: errData, encoding: .utf8) ?? ""
            throw BrewError.executionFailed(errMsg)
        }

        return String(data: outData, encoding: .utf8) ?? ""
    }

    typealias OutputStream = AsyncThrowingStream<String, Error>

    /// Register a streaming process so `cancelAll` can terminate it.
    private func registerProcess(_ process: Process, id: String) {
        runningProcesses[id] = process
    }

    private func unregisterProcess(id: String) {
        runningProcesses.removeValue(forKey: id)
    }

    private func streamOutput(
        arguments: [String],
        proxySettings: ProxySettings,
        taskPrefix: String
    ) -> OutputStream {
        let process = createProcess(arguments, proxySettings: proxySettings)
        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        return AsyncThrowingStream { continuation in
            let processID = UUID().uuidString
            let box = ProcessBox(process: process)

            Task { await self.registerProcess(process, id: processID) }

            continuation.onTermination = { @Sendable _ in
                if process.isRunning {
                    process.terminate()
                }
                Task { await self.unregisterProcess(id: processID) }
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
                Task { await self.unregisterProcess(id: processID) }
                continuation.finish(throwing: error)
                return
            }

            // Wait off the main thread without blocking the actor forever via a detached wait.
            DispatchQueue.global(qos: .userInitiated).async {
                process.waitUntilExit()

                outFH.readabilityHandler = nil
                errFH.readabilityHandler = nil

                let remainingOut = outFH.readDataToEndOfFile()
                if let text = String(data: remainingOut, encoding: .utf8), !text.isEmpty {
                    continuation.yield(text)
                }

                let remainingErr = errFH.readDataToEndOfFile()
                if let text = String(data: remainingErr, encoding: .utf8), !text.isEmpty {
                    errLock.lock()
                    errBox.value += text
                    errLock.unlock()
                    continuation.yield(text)
                }

                Task {
                    await self.unregisterProcess(id: processID)
                }

                // Suppress unused warning for box (keeps process retained until wait finishes)
                _ = box

                if process.terminationStatus != 0 {
                    if process.terminationStatus == 15 || process.terminationReason == .uncaughtSignal {
                        continuation.finish(throwing: BrewError.cancelled)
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

    /// Returns installed packages, using a short-lived cache unless `force` is true.
    func getInstalledPackages(proxySettings: ProxySettings, mode: ListMode, force: Bool = false) async throws -> [BrewPackage] {
        if !force, isCacheValid(), let cached = cachedPackages {
            return cached
        }

        let packages: [BrewPackage]
        switch mode {
        case .fast:
            packages = getInstalledPackagesFast()
        case .precise:
            packages = try await getInstalledPackagesViaBrew(proxySettings: proxySettings)
        }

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
                    resolvedPath = dest.hasPrefix("/") ? dest : ((pkgPath as NSString).deletingLastPathComponent as NSString).appendingPathComponent(dest)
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

    func getInstalledPackagesViaBrew(proxySettings: ProxySettings) async throws -> [BrewPackage] {
        if isCacheValid(), let cached = cachedPackages {
            return cached
        }

        async let formulaeOutput = runProcess(["list", "--formula", "--versions"], proxySettings: proxySettings, taskID: nextProcessID("list_f"))
        async let casksOutput = runProcess(["list", "--cask", "--versions"], proxySettings: proxySettings, taskID: nextProcessID("list_c"))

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

        cachedPackages = packages
        cacheDate = Date()
        return packages
    }

    func enrichPackageDetails(_ name: String, isCask: Bool, proxySettings: ProxySettings) async throws -> BrewPackage? {
        let output = try await runProcess(["info", "--json=v2", name], proxySettings: proxySettings, taskID: nextProcessID("enrich"))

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
        let output = try await runProcess(["search", "--json=v2", query], proxySettings: proxySettings, taskID: nextProcessID("search"))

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

    nonisolated func doctorStreaming(proxySettings: ProxySettings, verbose: Bool = false) -> OutputStream {
        var args = ["doctor"]
        if verbose { args.append("-v") }
        return streamViaShared(arguments: args, proxySettings: proxySettings, taskPrefix: "doctor")
    }

    nonisolated private func streamViaShared(arguments: [String], proxySettings: ProxySettings, taskPrefix: String) -> OutputStream {
        AsyncThrowingStream { continuation in
            Task {
                let stream = await BrewService.shared.streamOutput(
                    arguments: arguments,
                    proxySettings: proxySettings,
                    taskPrefix: taskPrefix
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
        async let formulaDepsOutput = runProcess(["deps", "--1", "--installed", "--formula"], proxySettings: proxySettings, taskID: nextProcessID("deps_f"))
        async let caskDepsOutput = runProcess(["deps", "--1", "--installed", "--cask"], proxySettings: proxySettings, taskID: nextProcessID("deps_c"))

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
            // Cycle: stop expanding this branch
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

// MARK: - Helpers for stream concurrency

private final class ProcessBox: @unchecked Sendable {
    let process: Process
    init(process: Process) { self.process = process }
}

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
