import SwiftUI

@main
struct SwiftBrewApp: App {
    @StateObject private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appState)
                .environment(\.locale, appState.currentLocale ?? .current)
                .preferredColorScheme(appState.colorScheme)
                .id("\(appState.language.rawValue)-\(appState.theme.rawValue)")
        }
        .windowStyle(.titleBar)
        .defaultSize(width: 900, height: 600)

        Settings {
            SettingsView()
                .environmentObject(appState)
                .environment(\.locale, appState.currentLocale ?? .current)
                .preferredColorScheme(appState.colorScheme)
        }
    }
}
