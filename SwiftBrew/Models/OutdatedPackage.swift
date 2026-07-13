import Foundation

struct OutdatedPackage: Identifiable, Hashable {
    var id: String { "\(isCask ? "cask" : "formula"):\(name)" }

    let name: String
    let installedVersion: String
    let latestVersion: String
    let isCask: Bool
    let pinned: Bool

    var displayVersion: String {
        "\(installedVersion) → \(latestVersion)"
    }
}
