import Foundation

struct OutdatedPackage: Identifiable, Hashable {
    let id = UUID()
    let name: String
    let installedVersion: String
    let latestVersion: String
    let isCask: Bool
    let pinned: Bool

    var displayVersion: String {
        "\(installedVersion) → \(latestVersion)"
    }
}
