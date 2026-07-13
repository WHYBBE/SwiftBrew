import Foundation

struct BrewPackage: Identifiable, Hashable {
    /// Stable across reloads / enrich so list selection and focus survive updates.
    var id: String { "\(isCask ? "cask" : "formula"):\(name)" }

    let name: String
    let fullName: String
    let desc: String?
    let homepage: String?
    let installedVersion: String?
    let latestVersion: String?
    let isOutdated: Bool
    let isInstalled: Bool
    let isCask: Bool
    let isPinned: Bool

    var tap: String?
    var license: String?
    var dependencies: [String]
    var buildDependencies: [String]
    var aliases: [String]
    var kegOnly: Bool

    var displayVersion: String {
        if let installed = installedVersion, let latest = latestVersion, isOutdated {
            return "\(installed) → \(latest)"
        }
        return installedVersion ?? latestVersion ?? "-"
    }

    init(
        name: String,
        fullName: String,
        desc: String? = nil,
        homepage: String? = nil,
        installedVersion: String? = nil,
        latestVersion: String? = nil,
        isOutdated: Bool = false,
        isInstalled: Bool = true,
        isCask: Bool = false,
        isPinned: Bool = false,
        tap: String? = nil,
        license: String? = nil,
        dependencies: [String] = [],
        buildDependencies: [String] = [],
        aliases: [String] = [],
        kegOnly: Bool = false
    ) {
        self.name = name
        self.fullName = fullName
        self.desc = desc
        self.homepage = homepage
        self.installedVersion = installedVersion
        self.latestVersion = latestVersion
        self.isOutdated = isOutdated
        self.isInstalled = isInstalled
        self.isCask = isCask
        self.isPinned = isPinned
        self.tap = tap
        self.license = license
        self.dependencies = dependencies
        self.buildDependencies = buildDependencies
        self.aliases = aliases
        self.kegOnly = kegOnly
    }

    func withOutdated(_ outdated: Bool, installedVersion: String? = nil, latestVersion: String? = nil, isPinned: Bool? = nil) -> BrewPackage {
        BrewPackage(
            name: name,
            fullName: fullName,
            desc: desc,
            homepage: homepage,
            installedVersion: installedVersion ?? self.installedVersion,
            latestVersion: latestVersion ?? self.latestVersion,
            isOutdated: outdated,
            isInstalled: isInstalled,
            isCask: isCask,
            isPinned: isPinned ?? self.isPinned,
            tap: tap,
            license: license,
            dependencies: dependencies,
            buildDependencies: buildDependencies,
            aliases: aliases,
            kegOnly: kegOnly
        )
    }

    func withPinned(_ pinned: Bool) -> BrewPackage {
        BrewPackage(
            name: name,
            fullName: fullName,
            desc: desc,
            homepage: homepage,
            installedVersion: installedVersion,
            latestVersion: latestVersion,
            isOutdated: isOutdated,
            isInstalled: isInstalled,
            isCask: isCask,
            isPinned: pinned,
            tap: tap,
            license: license,
            dependencies: dependencies,
            buildDependencies: buildDependencies,
            aliases: aliases,
            kegOnly: kegOnly
        )
    }

    /// Merge local install state from an installed package snapshot (name + isCask match).
    func withLocalInstallState(from installed: BrewPackage?) -> BrewPackage {
        guard let installed else {
            return BrewPackage(
                name: name,
                fullName: fullName,
                desc: desc,
                homepage: homepage,
                installedVersion: nil,
                latestVersion: latestVersion,
                isOutdated: false,
                isInstalled: false,
                isCask: isCask,
                isPinned: false,
                tap: tap,
                license: license,
                dependencies: dependencies,
                buildDependencies: buildDependencies,
                aliases: aliases,
                kegOnly: kegOnly
            )
        }
        let outdated: Bool
        if let local = installed.installedVersion, let latest = latestVersion ?? installed.latestVersion {
            outdated = installed.isOutdated || local != latest
        } else {
            outdated = installed.isOutdated
        }
        return BrewPackage(
            name: name,
            fullName: fullName.isEmpty ? installed.fullName : fullName,
            desc: desc ?? installed.desc,
            homepage: homepage ?? installed.homepage,
            installedVersion: installed.installedVersion,
            latestVersion: latestVersion ?? installed.latestVersion,
            isOutdated: outdated,
            isInstalled: true,
            isCask: isCask,
            isPinned: installed.isPinned,
            tap: tap ?? installed.tap,
            license: license ?? installed.license,
            dependencies: dependencies.isEmpty ? installed.dependencies : dependencies,
            buildDependencies: buildDependencies.isEmpty ? installed.buildDependencies : buildDependencies,
            aliases: aliases.isEmpty ? installed.aliases : aliases,
            kegOnly: kegOnly || installed.kegOnly
        )
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: BrewPackage, rhs: BrewPackage) -> Bool {
        lhs.id == rhs.id
    }
}
