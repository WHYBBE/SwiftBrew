import Foundation

extension BrewService {
    /// Merge `brew outdated` into installed list (best-effort).
    func mergeOutdatedMarkers(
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
                latestVersion: o.latestVersion,
                isPinned: o.pinned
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

    nonisolated func getInstalledPackagesFast() -> [BrewPackage] {
        let fm = FileManager.default
        var packages: [BrewPackage] = []
        let cellarPath = "/opt/homebrew/Cellar"
        let caskroomPath = "/opt/homebrew/Caskroom"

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

    func loadInstalledPackagesViaBrew(proxySettings: ProxySettings) async throws -> [BrewPackage] {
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
        let info = try BrewJSONDecoder.decode(BrewInfoJSON.self, from: output)
        if !isCask, let f = info.formulae.first {
            return f.toPackage()
        }
        if isCask, let c = info.casks.first {
            return c.toPackage(isInstalledHint: true)
        }
        if let f = info.formulae.first { return f.toPackage() }
        if let c = info.casks.first { return c.toPackage(isInstalledHint: true) }
        return nil
    }

    /// `brew search` has no `--json`; use formula/cask text search then enrich with `info --json=v2`.
    func searchPackages(query: String, proxySettings: ProxySettings) async throws -> [BrewPackage] {
        async let formulaeOut = runProcess(
            ["search", "--formulae", query],
            proxySettings: proxySettings,
            taskID: nextProcessID("search_f"),
            allowNonZeroExit: true
        )
        async let casksOut = runProcess(
            ["search", "--casks", query],
            proxySettings: proxySettings,
            taskID: nextProcessID("search_c"),
            allowNonZeroExit: true
        )

        let (formulaeRaw, casksRaw) = try await (formulaeOut, casksOut)
        let formulaNames = Self.parseSearchNames(formulaeRaw)
        let caskNames = Self.parseSearchNames(casksRaw)

        var packages: [BrewPackage] = []
        packages.append(contentsOf: formulaNames.map {
            BrewPackage(
                name: $0,
                fullName: $0,
                desc: nil,
                homepage: nil,
                installedVersion: nil,
                latestVersion: nil,
                isOutdated: false,
                isInstalled: false,
                isCask: false
            )
        })
        packages.append(contentsOf: caskNames.map {
            BrewPackage(
                name: $0,
                fullName: $0,
                desc: nil,
                homepage: nil,
                installedVersion: nil,
                latestVersion: nil,
                isOutdated: false,
                isInstalled: false,
                isCask: true
            )
        })

        // Enrich a bounded set so the search table has desc/version without huge delays.
        let enrichLimit = 40
        let toEnrich = Array(packages.prefix(enrichLimit))
        if !toEnrich.isEmpty {
            let names = toEnrich.map(\.name)
            if let enriched = try? await enrichSearchResults(names: names, proxySettings: proxySettings) {
                var byID: [String: BrewPackage] = [:]
                for pkg in enriched { byID[pkg.id] = pkg }
                packages = packages.map { byID[$0.id] ?? $0 }
            }
        }

        return packages
    }

    private static func parseSearchNames(_ output: String) -> [String] {
        output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty && !$0.hasPrefix("=") && !$0.hasPrefix("Error") }
            // Skip section headers sometimes printed as plain text
            .filter { !$0.hasSuffix(":") }
    }

    private func enrichSearchResults(names: [String], proxySettings: ProxySettings) async throws -> [BrewPackage] {
        var args = ["info", "--json=v2"]
        args.append(contentsOf: names)
        let output = try await runProcess(args, proxySettings: proxySettings, taskID: nextProcessID("search_info"))
        let info = try BrewJSONDecoder.decode(BrewInfoJSON.self, from: output)
        var packages: [BrewPackage] = []
        // Install state is merged later from the local installed snapshot.
        packages.append(contentsOf: info.formulae.map {
            BrewPackage(
                name: $0.name,
                fullName: $0.fullName ?? $0.name,
                desc: $0.desc,
                homepage: $0.homepage,
                installedVersion: $0.installed?.first?.version,
                latestVersion: $0.versions?.stable,
                isOutdated: $0.outdated ?? false,
                isInstalled: !($0.installed?.isEmpty ?? true),
                isCask: false,
                isPinned: $0.pinned ?? false,
                tap: $0.tap,
                license: $0.license,
                dependencies: $0.dependencies ?? [],
                buildDependencies: $0.buildDependencies ?? [],
                aliases: $0.aliases ?? [],
                kegOnly: $0.kegOnly ?? false
            )
        })
        packages.append(contentsOf: info.casks.map { $0.toPackage(isInstalledHint: false) })
        return packages
    }

    func getOutdatedPackages(proxySettings: ProxySettings, greedy: Bool = false) async throws -> [OutdatedPackage] {
        var args = ["outdated", "--json=v2"]
        if greedy { args.append("--greedy") }
        let output = try await runProcess(args, proxySettings: proxySettings, taskID: nextProcessID("outdated"))
        let decoded = try BrewJSONDecoder.decode(BrewOutdatedJSON.self, from: output)
        var packages: [OutdatedPackage] = []
        packages.append(contentsOf: decoded.formulae.map { $0.toOutdated(isCask: false) })
        packages.append(contentsOf: decoded.casks.map { $0.toOutdated(isCask: true) })
        return packages
    }

    func listServices(proxySettings: ProxySettings) async throws -> [BrewServiceItem] {
        let output = try await runProcess(
            ["services", "info", "--all", "--json"],
            proxySettings: proxySettings,
            taskID: nextProcessID("services")
        )
        let items = try BrewJSONDecoder.decode([BrewServiceJSON].self, from: output)
        return items.map { $0.toItem() }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    func listTaps(proxySettings: ProxySettings) async throws -> [BrewTapInfo] {
        let output = try await runProcess(
            ["tap-info", "--json=v1", "--installed"],
            proxySettings: proxySettings,
            taskID: nextProcessID("taps")
        )
        let items = try BrewJSONDecoder.decode([BrewTapJSON].self, from: output)
        return items.map { $0.toInfo() }.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    /// Packages that depend on `name` among installed packages.
    func usesInstalled(name: String, recursive: Bool, proxySettings: ProxySettings) async throws -> [String] {
        var args = ["uses", "--installed"]
        if recursive { args.append("--recursive") }
        args.append(name)
        let output = try await runProcess(args, proxySettings: proxySettings, taskID: nextProcessID("uses"))
        return output
            .components(separatedBy: .newlines)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .sorted()
    }

    /// Formulae that are not dependencies of other installed formulae.
    func listLeaves(proxySettings: ProxySettings) async throws -> Set<String> {
        let output = try await runProcess(
            ["leaves"],
            proxySettings: proxySettings,
            taskID: nextProcessID("leaves_list")
        )
        return Set(
            output
                .components(separatedBy: .newlines)
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty }
        )
    }
}
