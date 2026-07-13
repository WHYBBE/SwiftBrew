import SwiftUI
import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        // SPM / swift run launches as a non-bundled process (prohibited activation).
        // Promote to a regular app so it appears in Dock and can take focus.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        true
    }
}

@main
struct SwiftBrewApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var appDelegate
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
