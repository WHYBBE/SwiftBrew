import SwiftUI

enum ListMode: String, CaseIterable {
    case fast = "fast"
    case precise = "precise"

    var displayName: String {
        switch self {
        case .fast: return L10n.modeFast
        case .precise: return L10n.modePrecise
        }
    }

    var desc: String {
        switch self {
        case .fast: return L10n.modeFastDesc
        case .precise: return L10n.modePreciseDesc
        }
    }
}

class AppState: ObservableObject {
    @Published var showSettings = false
    @Published var proxySettings = ProxySettings()

    @Published var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "app_language") }
    }

    @Published var theme: AppTheme {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "app_theme") }
    }

    @Published var listMode: ListMode {
        didSet { UserDefaults.standard.set(listMode.rawValue, forKey: "list_mode") }
    }

    init() {
        let langRaw = UserDefaults.standard.string(forKey: "app_language") ?? "system"
        self.language = AppLanguage(rawValue: langRaw) ?? .system

        let themeRaw = UserDefaults.standard.string(forKey: "app_theme") ?? "system"
        self.theme = AppTheme(rawValue: themeRaw) ?? .system

        let modeRaw = UserDefaults.standard.string(forKey: "list_mode") ?? "fast"
        self.listMode = ListMode(rawValue: modeRaw) ?? .fast
    }

    var currentLocale: Locale? {
        if let id = language.localeIdentifier {
            return Locale(identifier: id)
        }
        return nil
    }

    var colorScheme: ColorScheme? {
        theme.colorScheme
    }
}
