import Foundation

extension BrewService {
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
