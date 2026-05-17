import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        TabView {
            appearanceTab
                .tabItem {
                    Label(L10n.appearance, systemImage: "paintbrush")
                }

            proxySettingsTab
                .tabItem {
                    Label(L10n.proxy, systemImage: "network")
                }

            brewSettingsTab
                .tabItem {
                    Label(L10n.homebrew, systemImage: "terminal")
                }
        }
        .frame(width: 450, height: 380)
    }

    private var appearanceTab: some View {
        Form {
            Section(L10n.appearance) {
                Picker(L10n.language, selection: $appState.language) {
                    Text(L10n.systemLang).tag(AppLanguage.system)
                    Text(L10n.english).tag(AppLanguage.en)
                    Text(L10n.simplifiedChinese).tag(AppLanguage.zhCN)
                }

                Picker(L10n.theme, selection: $appState.theme) {
                    Text(L10n.systemTheme).tag(AppTheme.system)
                    Text(L10n.light).tag(AppTheme.light)
                    Text(L10n.dark).tag(AppTheme.dark)
                }

                Picker(L10n.listMode, selection: $appState.listMode) {
                    ForEach(ListMode.allCases, id: \.self) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }

                if appState.listMode == .fast {
                    Text(L10n.modeFastDesc)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                } else {
                    Text(L10n.modePreciseDesc)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }

            if appState.language != .system {
                Section {
                    Text(appState.language == .zhCN
                         ? "语言更改将在重启后完全生效。"
                         : "Language changes will fully take effect after restart.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
    }

    private var proxySettingsTab: some View {
        Form {
            Section(L10n.proxyConfig) {
                Picker(L10n.proxyType, selection: $appState.proxySettings.proxyType) {
                    ForEach(ProxyType.allCases, id: \.self) { type in
                        Text(type.displayName).tag(type)
                    }
                }

                if appState.proxySettings.proxyType == .http {
                    TextField(L10n.host, text: $appState.proxySettings.httpHost)
                        .textFieldStyle(.roundedBorder)
                    TextField(L10n.port, text: $appState.proxySettings.httpPort)
                        .textFieldStyle(.roundedBorder)
                }

                if appState.proxySettings.proxyType == .socks5 {
                    TextField(L10n.host, text: $appState.proxySettings.socks5Host)
                        .textFieldStyle(.roundedBorder)
                    TextField(L10n.port, text: $appState.proxySettings.socks5Port)
                        .textFieldStyle(.roundedBorder)
                }
            }

            if appState.proxySettings.proxyType != .none && appState.proxySettings.proxyType != .system {
                Section(L10n.currentProxy) {
                    Text(proxyDisplayString)
                        .font(.system(.body, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }

            if appState.proxySettings.proxyType == .system {
                Section {
                    Text(L10n.systemProxyInfo)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding()
    }

    private var proxyDisplayString: String {
        switch appState.proxySettings.proxyType {
        case .http:
            return "http://\(appState.proxySettings.httpHost):\(appState.proxySettings.httpPort)"
        case .socks5:
            return "socks5://\(appState.proxySettings.socks5Host):\(appState.proxySettings.socks5Port)"
        default:
            return ""
        }
    }

    private var brewSettingsTab: some View {
        VStack(spacing: 16) {
            Text(L10n.homebrewPath)
                .font(.headline)
            Text("/opt/homebrew/bin/brew")
                .font(.system(.body, design: .monospaced))
                .foregroundStyle(.secondary)
                .textSelection(.enabled)

            Divider()

            VStack(spacing: 8) {
                Text(L10n.homebrewInfo1)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                Text(L10n.homebrewInfo2)
                    .font(.callout)
                    .foregroundStyle(.secondary)
            }

            Spacer()

            Text("SwiftBrew v1.0")
                .font(.caption)
                .foregroundStyle(.tertiary)
        }
        .padding()
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}
