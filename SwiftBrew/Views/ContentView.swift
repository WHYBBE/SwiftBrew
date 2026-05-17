import SwiftUI

struct ContentView: View {
    @EnvironmentObject var appState: AppState

    var body: some View {
        TabView {
            PackageListView(proxySettings: appState.proxySettings, appState: appState)
                .tabItem {
                    Label(L10n.packages, systemImage: "cube.box")
                }

            SearchView(proxySettings: appState.proxySettings)
                .tabItem {
                    Label(L10n.search, systemImage: "magnifyingglass")
                }

            OperationsView(proxySettings: appState.proxySettings)
                .tabItem {
                    Label(L10n.operations, systemImage: "wrench.and.screwdriver")
                }

            DependencyTreeView(proxySettings: appState.proxySettings)
                .tabItem {
                    Label(L10n.dependencies, systemImage: "point.3.connected.triangle.linear.dots")
                }
        }
    }
}
