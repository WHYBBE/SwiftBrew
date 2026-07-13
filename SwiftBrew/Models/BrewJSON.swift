import Foundation

// MARK: - Shared brew --json=v2 DTOs

struct BrewInfoJSON: Decodable {
    let formulae: [BrewFormulaJSON]
    let casks: [BrewCaskJSON]
}

struct BrewFormulaJSON: Decodable {
    let name: String
    let fullName: String?
    let desc: String?
    let homepage: String?
    let tap: String?
    let license: String?
    let versions: BrewVersionsJSON?
    let installed: [BrewInstalledJSON]?
    let dependencies: [String]?
    let buildDependencies: [String]?
    let aliases: [String]?
    let kegOnly: Bool?
    let outdated: Bool?
    let pinned: Bool?

    enum CodingKeys: String, CodingKey {
        case name, desc, homepage, tap, license, versions, installed
        case dependencies, aliases, outdated, pinned
        case fullName = "full_name"
        case buildDependencies = "build_dependencies"
        case kegOnly = "keg_only"
    }

    func toPackage() -> BrewPackage {
        let stable = versions?.stable
        let installedVersion = installed?.first?.version
        let isInstalled = !(installed?.isEmpty ?? true)
        let isOutdated = outdated ?? (installedVersion != nil && installedVersion != stable)
        return BrewPackage(
            name: name,
            fullName: fullName ?? name,
            desc: desc,
            homepage: homepage,
            installedVersion: installedVersion,
            latestVersion: stable,
            isOutdated: isOutdated,
            isInstalled: isInstalled,
            isCask: false,
            isPinned: pinned ?? false,
            tap: tap,
            license: license,
            dependencies: dependencies ?? [],
            buildDependencies: buildDependencies ?? [],
            aliases: aliases ?? [],
            kegOnly: kegOnly ?? false
        )
    }
}

struct BrewCaskJSON: Decodable {
    let token: String?
    let fullToken: String?
    let fullName: String?
    let desc: String?
    let homepage: String?
    let tap: String?
    let version: String?
    let name: [String]?
    let outdated: Bool?
    /// Installed version string when present (e.g. "149.0...")
    let installed: String?

    enum CodingKeys: String, CodingKey {
        case token, desc, homepage, tap, version, name, outdated, installed
        case fullToken = "full_token"
        case fullName = "full_name"
    }

    func toPackage(isInstalledHint: Bool = true) -> BrewPackage {
        let pkgName = token ?? fullToken ?? fullName ?? ""
        let full = fullToken ?? fullName ?? pkgName
        let appNames = name ?? []
        return BrewPackage(
            name: pkgName,
            fullName: full,
            desc: desc,
            homepage: homepage,
            installedVersion: installed ?? (isInstalledHint ? version : nil),
            latestVersion: version,
            isOutdated: outdated ?? false,
            isInstalled: installed != nil || isInstalledHint,
            isCask: true,
            tap: tap,
            aliases: appNames
        )
    }

    func toSearchPackage() -> BrewPackage {
        let pkgName = token ?? fullToken ?? fullName ?? ""
        let full = fullToken ?? fullName ?? pkgName
        return BrewPackage(
            name: pkgName,
            fullName: full,
            desc: desc,
            homepage: homepage,
            installedVersion: nil,
            latestVersion: version,
            isOutdated: false,
            isInstalled: false,
            isCask: true,
            tap: tap,
            aliases: name ?? []
        )
    }
}

struct BrewVersionsJSON: Decodable {
    let stable: String?
}

struct BrewInstalledJSON: Decodable {
    let version: String?
}

struct BrewOutdatedJSON: Decodable {
    let formulae: [BrewOutdatedItemJSON]
    let casks: [BrewOutdatedItemJSON]
}

struct BrewOutdatedItemJSON: Decodable {
    let name: String
    let installedVersions: [String]?
    let currentVersion: String?
    let pinned: Bool?

    enum CodingKeys: String, CodingKey {
        case name, pinned
        case installedVersions = "installed_versions"
        case currentVersion = "current_version"
    }

    func toOutdated(isCask: Bool) -> OutdatedPackage {
        let current = currentVersion ?? ""
        return OutdatedPackage(
            name: name,
            installedVersion: installedVersions?.first ?? current,
            latestVersion: current,
            isCask: isCask,
            pinned: pinned ?? false
        )
    }
}

struct BrewSearchJSON: Decodable {
    let formulae: [BrewFormulaJSON]?
    let casks: [BrewCaskJSON]?
}

enum BrewJSONDecoder {
    static let shared: JSONDecoder = {
        let d = JSONDecoder()
        return d
    }()

    static func decode<T: Decodable>(_ type: T.Type, from string: String) throws -> T {
        guard let data = string.data(using: .utf8) else { throw BrewError.parseError }
        do {
            return try shared.decode(T.self, from: data)
        } catch {
            throw BrewError.parseError
        }
    }
}
