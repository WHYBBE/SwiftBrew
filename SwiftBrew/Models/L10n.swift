import SwiftUI

enum AppLanguage: String, CaseIterable {
    case system = "system"
    case en = "en"
    case zhCN = "zh-CN"

    var displayName: String {
        switch self {
        case .system: return "System"
        case .en: return "English"
        case .zhCN: return "简体中文"
        }
    }

    var localeIdentifier: String? {
        switch self {
        case .system: return nil
        case .en: return "en"
        case .zhCN: return "zh-CN"
        }
    }
}

enum AppTheme: String, CaseIterable {
    case system = "system"
    case light = "light"
    case dark = "dark"

    var displayName: String {
        switch self {
        case .system: return "System"
        case .light: return "Light"
        case .dark: return "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: return nil
        case .light: return .light
        case .dark: return .dark
        }
    }
}

enum L10n {
    private static var current: AppLanguage {
        let raw = UserDefaults.standard.string(forKey: "app_language") ?? "system"
        return AppLanguage(rawValue: raw) ?? .system
    }

    private static var locale: String {
        if let id = current.localeIdentifier { return id }
        return Locale.current.language.languageCode?.identifier ?? "en"
    }

    private static var isZH: Bool { locale.hasPrefix("zh") }

    static var currentIsZH: Bool { isZH }

    // MARK: - General
    static var packages: String { isZH ? "包管理" : "Packages" }
    static var search: String { isZH ? "搜索" : "Search" }
    static var refresh: String { isZH ? "刷新" : "Refresh" }
    static var updateHomebrew: String { isZH ? "更新 Homebrew" : "Update Homebrew" }
    static var upgradeAll: String { isZH ? "全部升级" : "Upgrade All" }
    static var ok: String { isZH ? "好" : "OK" }
    static var close: String { isZH ? "关闭" : "Close" }
    static var cancel: String { isZH ? "取消" : "Cancel" }
    static var install: String { isZH ? "安装" : "Install" }
    static var uninstall: String { isZH ? "卸载" : "Uninstall" }
    static var upgrade: String { isZH ? "升级" : "Upgrade" }
    static var output: String { isZH ? "输出" : "Output" }
    static var error: String { isZH ? "错误" : "Error" }

    // MARK: - Filters
    static var all: String { isZH ? "全部" : "All" }
    static var formulae: String { isZH ? "Formulae" : "Formulae" }
    static var casks: String { isZH ? "Casks" : "Casks" }
    static var outdated: String { isZH ? "可更新" : "Outdated" }

    // MARK: - Package
    static var formula: String { isZH ? "Formula" : "Formula" }
    static var cask: String { isZH ? "Cask" : "Cask" }
    static var outdatedTag: String { isZH ? "可更新" : "outdated" }
    static var installed: String { isZH ? "已安装" : "Installed" }
    static var notInstalled: String { isZH ? "未安装" : "Not installed" }
    static var description: String { isZH ? "描述" : "Description" }
    static var homepage: String { isZH ? "主页" : "Homepage" }
    static var version: String { isZH ? "版本" : "Version" }
    static var localVersion: String { isZH ? "本机版本" : "Local Version" }
    static var repoVersion: String { isZH ? "仓库版本" : "Repo Version" }
    static var fullName: String { isZH ? "完整名称" : "Full Name" }
    static var packageInfo: String { isZH ? "包信息" : "Package Info" }
    static var actions: String { isZH ? "操作" : "Actions" }
    static var tap: String { isZH ? "源" : "Tap" }
    static var pkgLicense: String { isZH ? "许可证" : "License" }
    static var deps: String { isZH ? "依赖" : "Dependencies" }
    static var buildDeps: String { isZH ? "构建依赖" : "Build Dependencies" }
    static var aliases: String { isZH ? "别名" : "Aliases" }
    static var kegOnly: String { isZH ? "仅 Keg" : "Keg Only" }
    static var kegOnlyDesc: String { isZH ? "未自动符号链接到标准路径" : "Not symlinked into standard path automatically" }
    static var status: String { isZH ? "状态" : "Status" }
    static var upToDate: String { isZH ? "已是最新" : "Up to date" }
    static var canUpgrade: String { isZH ? "可升级" : "Upgrade available" }

    // MARK: - Loading
    static var loadingPackages: String { isZH ? "正在加载包列表..." : "Loading packages..." }
    static var selectPackage: String { isZH ? "选择一个包" : "Select a package" }

    // MARK: - Search
    static var searchPackages: String { isZH ? "搜索包..." : "Search packages..." }
    static var searching: String { isZH ? "搜索中..." : "Searching..." }
    static var noResults: String { isZH ? "无结果" : "No Results" }
    static var noResultsDesc: String { isZH ? "未找到" : "No packages found for" }
    static var searchDetailHint: String { isZH ? "在左侧选择一个搜索结果查看详情" : "Select a search result on the left to view details" }
    static var type: String { isZH ? "类型" : "Type" }

    // MARK: - Settings
    static var settings: String { isZH ? "设置" : "Settings" }
    static var proxy: String { isZH ? "代理" : "Proxy" }
    static var homebrew: String { isZH ? "Homebrew" : "Homebrew" }
    static var appearance: String { isZH ? "外观" : "Appearance" }
    static var proxyConfig: String { isZH ? "代理配置" : "Proxy Configuration" }
    static var proxyType: String { isZH ? "代理类型" : "Proxy Type" }
    static var host: String { isZH ? "主机" : "Host" }
    static var port: String { isZH ? "端口" : "Port" }
    static var currentProxy: String { isZH ? "当前代理" : "Current Proxy" }
    static var systemProxyInfo: String { isZH ? "使用系统偏好设置 > 网络中配置的系统代理。" : "Uses the system proxy settings configured in System Preferences > Network." }
    static var homebrewPath: String { isZH ? "Homebrew 路径" : "Homebrew Path" }
    static var homebrewInfo1: String { isZH ? "SwiftBrew 使用默认的 Homebrew 路径。" : "SwiftBrew uses the default Homebrew path." }
    static var homebrewInfo2: String { isZH ? "请确保在使用前已安装 Homebrew。" : "Make sure Homebrew is installed before using this app." }

    // MARK: - Appearance
    static var language: String { isZH ? "语言" : "Language" }
    static var theme: String { isZH ? "主题" : "Theme" }
    static var listMode: String { isZH ? "列表模式" : "List Mode" }
    static var modeFast: String { isZH ? "快速" : "Fast" }
    static var modePrecise: String { isZH ? "精准" : "Precise" }
    static var modeFastDesc: String { isZH ? "直接读取文件系统，极速加载，并异步标记可更新包" : "Read filesystem directly for instant load; outdated markers filled in via brew" }
    static var detailLoadFailed: String { isZH ? "无法加载包详情" : "Failed to load package details" }
    static var modePreciseDesc: String { isZH ? "调用 brew 命令，结果精确完整" : "Call brew commands, accurate and complete" }

    // MARK: - Proxy Types
    static var noProxy: String { isZH ? "无代理" : "No Proxy" }
    static var systemProxy: String { isZH ? "系统代理" : "System Proxy" }
    static var httpProxy: String { isZH ? "HTTP 代理" : "HTTP Proxy" }
    static var socks5Proxy: String { isZH ? "SOCKS5 代理" : "SOCKS5 Proxy" }

    // MARK: - Language/Theme options
    static var systemLang: String { isZH ? "跟随系统" : "System" }
    static var english: String { "English" }
    static var simplifiedChinese: String { "简体中文" }
    static var systemTheme: String { isZH ? "跟随系统" : "System" }
    static var light: String { isZH ? "浅色" : "Light" }
    static var dark: String { isZH ? "深色" : "Dark" }

    // MARK: - Operations
    static var operations: String { isZH ? "操作" : "Operations" }
    static var execute: String { isZH ? "执行" : "Run" }
    static var opUpdate: String { isZH ? "更新索引" : "Update" }
    static var opUpdateDesc: String { isZH ? "更新 Homebrew 和 Tap 索引" : "Update Homebrew and tap indexes" }
    static var opUpgrade: String { isZH ? "全部升级" : "Upgrade All" }
    static var opUpgradeDesc: String { isZH ? "升级所有过时的包" : "Upgrade all outdated packages" }
    static var opDoctor: String { isZH ? "诊断" : "Doctor" }
    static var opDoctorDesc: String { isZH ? "检查 Homebrew 安装问题" : "Check Homebrew installation for issues" }
    static var opCleanup: String { isZH ? "清理" : "Cleanup" }
    static var opCleanupDesc: String { isZH ? "清理旧版本与下载缓存" : "Remove old versions and download cache" }
    static var opLeaves: String { isZH ? "叶子包" : "Leaves" }
    static var opLeavesDesc: String { isZH ? "列出未被依赖的已安装包" : "List installed packages that nothing depends on" }
    static var opAutoremove: String { isZH ? "自动移除" : "Autoremove" }
    static var opAutoremoveDesc: String { isZH ? "移除不再需要的依赖" : "Remove unused dependencies" }
    static var dryRun: String { isZH ? "仅预览" : "Dry Run" }
    static var reinstall: String { isZH ? "重装" : "Reinstall" }
    static var pin: String { isZH ? "固定版本" : "Pin" }
    static var unpin: String { isZH ? "取消固定" : "Unpin" }
    static var pinned: String { isZH ? "已固定" : "Pinned" }

    // MARK: - Operations - Upgrade
    static var greedy: String { isZH ? "含自动更新" : "Greedy" }
    static var verboseOutput: String { isZH ? "详细输出" : "Verbose" }
    static var upgradeList: String { isZH ? "可升级列表" : "Upgradable Packages" }
    static var upgradeSelected: String { isZH ? "升级选中" : "Upgrade Selected" }
    static var selectAll: String { isZH ? "全选" : "Select All" }
    static var deselectAll: String { isZH ? "取消全选" : "Deselect All" }

    // MARK: - Permission
    static var permissionWarning: String { isZH ? "无法写入 /Applications" : "Cannot Write to /Applications" }
    static var permissionDesc: String { isZH ? "Cask 需要将 .app 写入 /Applications，当前无写权限。Formula 升级不受影响。" : "Casks need to write .app bundles to /Applications; write access is missing. Formula upgrades are not affected." }
    static var caskDisabled: String { isZH ? "需要写权限" : "Needs Write Access" }
    static var openSystemSettings: String { isZH ? "打开系统设置" : "Open System Settings" }

    // MARK: - Dependencies
    static var dependencies: String { isZH ? "依赖" : "Dependencies" }
    static var searchDeps: String { isZH ? "搜索依赖..." : "Search dependencies..." }
    static var loadingDeps: String { isZH ? "正在加载依赖关系..." : "Loading dependencies..." }
    static var noDeps: String { isZH ? "无依赖数据" : "No Dependencies" }
    static var noDepsDesc: String { isZH ? "未找到已安装的包依赖关系" : "No installed package dependencies found" }
    static var systemDeps: String { isZH ? "系统依赖" : "system deps" }
    static var usedBy: String { isZH ? "被以下包依赖" : "Required By" }
    static var noReverseDeps: String { isZH ? "没有已安装的包依赖它" : "No installed packages depend on this" }

    // MARK: - Uninstall confirm
    static var confirmUninstallTitle: String { isZH ? "确认卸载" : "Confirm Uninstall" }
    static var checkingDependents: String { isZH ? "正在检查反向依赖..." : "Checking reverse dependencies..." }
    static var confirmUninstallNoDeps: String { isZH ? "确定卸载「%@」？" : "Uninstall \"%@\"?" }
    static var confirmUninstallWithDeps: String { isZH ? "确定卸载「%@」？以下已安装包依赖它：%@" : "Uninstall \"%@\"? Required by installed packages: %@" }

    // MARK: - Services
    static var services: String { isZH ? "服务" : "Services" }
    static var searchServices: String { isZH ? "搜索服务..." : "Search services..." }
    static var loadingServices: String { isZH ? "正在加载服务..." : "Loading services..." }
    static var noServices: String { isZH ? "无服务" : "No Services" }
    static var noServicesDesc: String { isZH ? "未找到 Homebrew 管理的服务" : "No Homebrew-managed services found" }
    static var start: String { isZH ? "启动" : "Start" }
    static var stop: String { isZH ? "停止" : "Stop" }
    static var restart: String { isZH ? "重启" : "Restart" }
    static var user: String { isZH ? "用户" : "User" }

    // MARK: - Taps
    static var taps: String { isZH ? "源 (Tap)" : "Taps" }
    static var searchTaps: String { isZH ? "搜索源..." : "Search taps..." }
    static var loadingTaps: String { isZH ? "正在加载源..." : "Loading taps..." }
    static var noTaps: String { isZH ? "无源" : "No Taps" }
    static var noTapsDesc: String { isZH ? "未找到已安装的 Tap" : "No installed taps found" }
    static var addTap: String { isZH ? "添加" : "Add" }
    static var untap: String { isZH ? "移除" : "Untap" }
    static var tapPlaceholder: String { isZH ? "user/repo 或 URL" : "user/repo or URL" }
    static var official: String { isZH ? "官方" : "Official" }
    static var remote: String { isZH ? "远程" : "Remote" }
    static var cannotUntapOfficial: String { isZH ? "不能移除官方 core/cask 源" : "Cannot untap official core/cask taps" }

    // MARK: - Missing
    static var opMissing: String { isZH ? "缺失依赖" : "Missing" }
    static var opMissingDesc: String { isZH ? "检查已安装包的缺失依赖" : "Check for missing dependencies of installed packages" }

    // MARK: - Link / Zap / Greedy
    static var link: String { isZH ? "链接" : "Link" }
    static var unlink: String { isZH ? "取消链接" : "Unlink" }
    static var uninstallZap: String { isZH ? "彻底卸载" : "Uninstall Zap" }
    static var upgradeGreedy: String { isZH ? "强制升级" : "Upgrade (Greedy)" }
    static var confirmZap: String { isZH ? "确定彻底卸载「%@」？将清除 Cask 残留文件（--zap）。" : "Zap uninstall \"%@\"? This removes leftover cask files (--zap)." }
    static var leavesOnly: String { isZH ? "叶子包" : "Leaves" }

    // MARK: - Bundle
    static var bundle: String { isZH ? "Brewfile" : "Brewfile" }
    static var bundleDesc: String { isZH ? "导出已安装软件清单，或从 Brewfile 一键安装。" : "Export installed packages or install from a Brewfile." }
    static var bundleDump: String { isZH ? "导出 Brewfile" : "Dump Brewfile" }
    static var bundleInstall: String { isZH ? "安装 Brewfile" : "Install Brewfile" }
    static var bundleDumpMessage: String { isZH ? "选择 Brewfile 保存位置" : "Choose where to save the Brewfile" }
    static var bundleInstallMessage: String { isZH ? "选择要安装的 Brewfile" : "Choose a Brewfile to install" }
    static var running: String { isZH ? "执行中..." : "Running..." }
}
