import Foundation

struct BrewPackage: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let fullName: String
    let desc: String?
    let homepage: String?
    let installedVersion: String?
    let latestVersion: String?
    let isOutdated: Bool
    let isInstalled: Bool
    let isCask: Bool

    var displayVersion: String {
        if let installed = installedVersion, let latest = latestVersion, isOutdated {
            return "\(installed) → \(latest)"
        }
        return installedVersion ?? latestVersion ?? "-"
    }
}
