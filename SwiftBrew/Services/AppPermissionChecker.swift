import Foundation

struct AppPermissionChecker {
    static let shared = AppPermissionChecker()

    private let testPaths = [
        "/Applications",
        NSHomeDirectory() + "/Applications"
    ]

    var hasAppManagementPermission: Bool {
        if isRunningAsRoot { return true }

        for path in testPaths {
            if isWritable(path) { return true }
        }

        if canWriteToCaskInstallPrefix { return true }

        return false
    }

    private var isRunningAsRoot: Bool {
        getuid() == 0
    }

    private func isWritable(_ path: String) -> Bool {
        FileManager.default.isWritableFile(atPath: path)
    }

    private var canWriteToCaskInstallPrefix: Bool {
        FileManager.default.isWritableFile(atPath: "/opt/homebrew/Caskroom")
    }

    var denialReason: String {
        if L10n.currentIsZH {
            return "SwiftBrew 无法写入 /Applications。安装或升级 Cask 需要将 .app 写入该目录。请确认对 /Applications 有写权限（必要时调整目录权限，或用管理员账号操作）。"
        }
        return "SwiftBrew cannot write to /Applications. Installing or upgrading casks requires placing .app bundles there. Ensure write access to /Applications (adjust directory permissions if needed, or use an admin account)."
    }
}
