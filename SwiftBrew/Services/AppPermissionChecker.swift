import Foundation

struct AppPermissionChecker {
    static let shared = AppPermissionChecker()

    private let testPaths = [
        "/Applications",
        "/usr/local/bin",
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
        let prefix = "/opt/homebrew"
        return FileManager.default.isWritableFile(atPath: prefix + "/Caskroom")
            || FileManager.default.isWritableFile(atPath: "/usr/local/Caskroom")
    }

    var denialReason: String {
        let isZH = L10n.currentIsZH
        if isZH {
            return "SwiftBrew 没有修改 /Applications 的权限。Cask 应用需要将 .app 写入 /Applications 目录。请在系统偏好设置 > 隐私与安全性 中授予完全磁盘访问权限，或使用 sudo 运行。"
        }
        return "SwiftBrew lacks permission to modify /Applications. Cask apps need to write .app bundles to /Applications. Grant Full Disk Access in System Preferences > Privacy & Security, or run with sudo."
    }
}
