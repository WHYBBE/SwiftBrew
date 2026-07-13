import Foundation

/// Lightweight cross-tab refresh signal after install / uninstall / upgrade / update.
enum PackageChangeCenter {
    static let packagesDidChange = Notification.Name("SwiftBrew.packagesDidChange")

    static func post() {
        NotificationCenter.default.post(name: packagesDidChange, object: nil)
    }
}
