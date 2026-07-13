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
        self.tap = tap
        self.license = license
        self.dependencies = dependencies
        self.buildDependencies = buildDependencies
        self.aliases = aliases
        self.kegOnly = kegOnly
    }

    func withOutdated(_ outdated: Bool, installedVersion: String? = nil, latestVersion: String? = nil) -> BrewPackage {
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
            tap: tap,
            license: license,
            dependencies: dependencies,
            buildDependencies: buildDependencies,
            aliases: aliases,
            kegOnly: kegOnly
        )
    }

    func hash(into hasher: inout Hasher) {
        hasher.combine(id)
    }

    static func == (lhs: BrewPackage, rhs: BrewPackage) -> Bool {
        lhs.id == rhs.id
    }
}
