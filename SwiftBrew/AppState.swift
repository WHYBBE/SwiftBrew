import SwiftUI

class AppState: ObservableObject {
    @Published var showSettings = false
    @Published var proxySettings = ProxySettings()

    @Published var language: AppLanguage {
        didSet { UserDefaults.standard.set(language.rawValue, forKey: "app_language") }
    }

    @Published var theme: AppTheme {
        didSet { UserDefaults.standard.set(theme.rawValue, forKey: "app_theme") }
    }

    init() {
        let langRaw = UserDefaults.standard.string(forKey: "app_language") ?? "system"
        self.language = AppLanguage(rawValue: langRaw) ?? .system

        let themeRaw = UserDefaults.standard.string(forKey: "app_theme") ?? "system"
        self.theme = AppTheme(rawValue: themeRaw) ?? .system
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
