import Foundation

actor BrewService {
    static let shared = BrewService()

    private let brewPath = "/opt/homebrew/bin/brew"
    private var cachedPackages: [BrewPackage]?
    private var cacheDate: Date?
    private let cacheTTL: TimeInterval = 120

    private var runningProcesses: [String: Process] = [:]

    private func createProcess(_ arguments: [String], proxySettings: ProxySettings) -> Process {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: brewPath)
        process.arguments = arguments
        let env = proxySettings.environmentVariables()
        process.environment = env
        return process
    }

    private func runProcess(_ arguments: [String], proxySettings: ProxySettings, taskID: String? = nil) async throws -> String {
        let process = createProcess(arguments, proxySettings: proxySettings)
        if let id = taskID {
            runningProcesses[id] = process
        }
        defer {
            if let id = taskID {
                runningProcesses.removeValue(forKey: id)
            }
        }

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        try process.run()

        let outData = outPipe.fileHandleForReading.readDataToEndOfFile()
        let errData = errPipe.fileHandleForReading.readDataToEndOfFile()
        process.waitUntilExit()

        if process.terminationStatus != 0 {
            let errMsg = String(data: errData, encoding: .utf8) ?? ""
            throw BrewError.executionFailed(errMsg)
        }

        return String(data: outData, encoding: .utf8) ?? ""
    }

    typealias OutputStream = AsyncThrowingStream<String, Error>

    nonisolated private func makeStreamingProcess(_ arguments: [String], proxySettings: ProxySettings) -> (Process, Pipe, Pipe) {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/brew")
        process.arguments = arguments
        process.environment = proxySettings.environmentVariables()

        let outPipe = Pipe()
        let errPipe = Pipe()
        process.standardOutput = outPipe
        process.standardError = errPipe

        return (process, outPipe, errPipe)
    }

    nonisolated private func streamOutput(process: Process, outPipe: Pipe, errPipe: Pipe) -> OutputStream {
        AsyncThrowingStream { continuation in
            let outFH = outPipe.fileHandleForReading
            let errFH = errPipe.fileHandleForReading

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

            var errOutput = ""
            errFH.readabilityHandler = { handle in
                let data = handle.availableData
                if data.isEmpty {
                    errFH.readabilityHandler = nil
                    return
                }
                if let text = String(data: data, encoding: .utf8) {
                    errOutput += text
                    continuation.yield(text)
                }
            }

            do {
                try process.run()
            } catch {
                continuation.finish(throwing: error)
                return
            }

            process.waitUntilExit()

            outFH.readabilityHandler = nil
            errFH.readabilityHandler = nil

            let remainingOut = outFH.readDataToEndOfFile()
            if let text = String(data: remainingOut, encoding: .utf8), !text.isEmpty {
                continuation.yield(text)
            }

            let remainingErr = errFH.readDataToEndOfFile()
            if let text = String(data: remainingErr, encoding: .utf8), !text.isEmpty {
                errOutput += text
                continuation.yield(text)
            }

            if process.terminationStatus != 0 {
                continuation.finish(throwing: BrewError.executionFailed(errOutput))
            } else {
                continuation.finish()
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

    nonisolated func getInstalledPackagesFast(proxySettings: ProxySettings) -> [BrewPackage] {
        let fm = FileManager.default
        var packages: [BrewPackage] = []

        let cellarPath = "/opt/homebrew/Cellar"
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

        let caskroomPath = "/opt/homebrew/Caskroom"
        if let caskroomContents = try? fm.contentsOfDirectory(atPath: caskroomPath) {
            for name in caskroomContents {
                let pkgPath = caskroomPath + "/" + name
                var isDir: ObjCBool = false

                var resolvedPath = pkgPath
                let attrs = try? fm.attributesOfItem(atPath: pkgPath)
                let isSymlink = (attrs?[.type] as? FileAttributeType) == .typeSymbolicLink
                if isSymlink, let dest = try? fm.destinationOfSymbolicLink(atPath: pkgPath) {
                    resolvedPath = dest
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
        async let formulaeOutput = runProcess(["list", "--formula", "--versions"], proxySettings: proxySettings, taskID: "brew_f")
        async let casksOutput = runProcess(["list", "--cask", "--versions"], proxySettings: proxySettings, taskID: "brew_c")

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

    func enrichPackageDetails(_ name: String, isCask: Bool, proxySettings: ProxySettings) async throws -> BrewPackage? {
        let output = try await runProcess(["info", "--json=v2", name], proxySettings: proxySettings, taskID: "enrich")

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
                isOutdated: outdated, isInstalled: installed != nil, isCask: false,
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

            return BrewPackage(
                name: name, fullName: fullName, desc: desc, homepage: homepage,
                installedVersion: version, latestVersion: version,
                isOutdated: outdated, isInstalled: true, isCask: true,
                tap: tap, aliases: appName.map { [$0] } ?? []
            )
        }

        return nil
    }

    func searchPackages(query: String, proxySettings: ProxySettings) async throws -> [BrewPackage] {
        let output = try await runProcess(["search", "--json=v2", query], proxySettings: proxySettings, taskID: "search")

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
                let fullName = c["full_name"] as? String ?? name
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
        let (p, o, e) = makeStreamingProcess(args, proxySettings: proxySettings)
        return streamOutput(process: p, outPipe: o, errPipe: e)
    }

    nonisolated func uninstallStreaming(name: String, isCask: Bool, proxySettings: ProxySettings) -> OutputStream {
        var args = ["uninstall"]
        if isCask { args.append("--cask") }
        args.append(name)
        let (p, o, e) = makeStreamingProcess(args, proxySettings: proxySettings)
        return streamOutput(process: p, outPipe: o, errPipe: e)
    }

    nonisolated func upgradeStreaming(name: String, proxySettings: ProxySettings) -> OutputStream {
        let (p, o, e) = makeStreamingProcess(["upgrade", name], proxySettings: proxySettings)
        return streamOutput(process: p, outPipe: o, errPipe: e)
    }

    nonisolated func updateBrewStreaming(proxySettings: ProxySettings, verbose: Bool = false) -> OutputStream {
        var args = ["update"]
        if verbose { args.append("-v") }
        let (p, o, e) = makeStreamingProcess(args, proxySettings: proxySettings)
        return streamOutput(process: p, outPipe: o, errPipe: e)
    }

    nonisolated func upgradeAllStreaming(proxySettings: ProxySettings, greedy: Bool = false, verbose: Bool = false) -> OutputStream {
        var args = ["upgrade"]
        if greedy { args.append("--greedy") }
        if verbose { args.append("-v") }
        let (p, o, e) = makeStreamingProcess(args, proxySettings: proxySettings)
        return streamOutput(process: p, outPipe: o, errPipe: e)
    }

    nonisolated func upgradeSelectedStreaming(names: [String], greedy: Bool = false, verbose: Bool = false, proxySettings: ProxySettings) -> OutputStream {
        var args = ["upgrade"]
        if greedy { args.append("--greedy") }
        if verbose { args.append("-v") }
        args.append(contentsOf: names)
        let (p, o, e) = makeStreamingProcess(args, proxySettings: proxySettings)
        return streamOutput(process: p, outPipe: o, errPipe: e)
    }

    nonisolated func doctorStreaming(proxySettings: ProxySettings, verbose: Bool = false) -> OutputStream {
        var args = ["doctor"]
        if verbose { args.append("-v") }
        let (p, o, e) = makeStreamingProcess(args, proxySettings: proxySettings)
        return streamOutput(process: p, outPipe: o, errPipe: e)
    }

    func getOutdatedPackages(proxySettings: ProxySettings, greedy: Bool = false) async throws -> [OutdatedPackage] {
        var args = ["outdated", "--json=v2"]
        if greedy { args.append("--greedy") }
        let output = try await runProcess(args, proxySettings: proxySettings, taskID: "outdated")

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

    func invalidateCache() {
        cachedPackages = nil
        cacheDate = nil
    }

    func getDependencyGraph(proxySettings: ProxySettings) async throws -> [DependencyNode] {
        async let formulaDepsOutput = runProcess(["deps", "--1", "--installed", "--formula"], proxySettings: proxySettings, taskID: "deps_f")
        async let caskDepsOutput = runProcess(["deps", "--1", "--installed", "--cask"], proxySettings: proxySettings, taskID: "deps_c")
        async let installed = getInstalledPackagesFast(proxySettings: proxySettings)

        let (formulaDepsRaw, caskDepsRaw, packages) = try await (formulaDepsOutput, caskDepsOutput, installed)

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

        var visited = Set<String>()

        func buildNode(name: String) -> DependencyNode {
            let deps = depMap[name] ?? []
            let childDeps = deps.filter { installedNames.contains($0) }
            let systemDeps = deps.filter { !installedNames.contains($0) }
            let children = childDeps.map { buildNode(name: $0) }

            return DependencyNode(
                name: name,
                isCask: isCaskMap[name] ?? false,
                version: versionMap[name],
                children: children,
                systemDependencies: systemDeps
            )
        }

        let sortedPackages = packages.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        return sortedPackages.map { pkg in
            visited.removeAll()
            return buildNode(name: pkg.name)
        }
    }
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
