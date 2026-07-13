import SwiftUI

struct SearchView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var viewModel: SearchViewModel

    init(proxySettings: ProxySettings) {
        _viewModel = StateObject(wrappedValue: SearchViewModel(proxySettings: proxySettings))
    }

    @State private var searchField = ""

    var body: some View {
        VStack(spacing: 0) {
            searchBar
                .padding()

            Divider()

            ZStack {
                NavigationSplitView {
                    resultsSidebar
                } detail: {
                    detailPane
                }
                .opacity(viewModel.results.isEmpty && !viewModel.isSearching ? 0 : 1)
                .allowsHitTesting(!(viewModel.results.isEmpty && !viewModel.isSearching))

                if viewModel.isSearching && viewModel.results.isEmpty {
                    ProgressView(L10n.searching)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(nsColor: .windowBackgroundColor).opacity(0.85))
                } else if viewModel.results.isEmpty && !viewModel.isSearching {
                    if searchField.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        ContentUnavailableView(
                            L10n.search,
                            systemImage: "magnifyingglass",
                            description: Text(L10n.searchPackages)
                        )
                    } else {
                        ContentUnavailableView(
                            L10n.noResults,
                            systemImage: "magnifyingglass",
                            description: Text("\(L10n.noResultsDesc) \"\(searchField)\"")
                        )
                    }
                }

                if viewModel.isSearching && !viewModel.results.isEmpty {
                    VStack {
                        ProgressView()
                            .controlSize(.small)
                            .padding(8)
                            .background(.ultraThinMaterial, in: Capsule())
                            .padding()
                        Spacer()
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                    .allowsHitTesting(false)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .task {
            await viewModel.prepare()
        }
        .alert(L10n.error, isPresented: .constant(viewModel.errorMessage != nil), actions: {
            Button(L10n.ok) { viewModel.errorMessage = nil }
        }, message: {
            Text(viewModel.errorMessage ?? "")
        })
        .sheet(isPresented: $viewModel.showOutput) {
            OutputSheet(output: viewModel.operationOutput ?? "", isPresented: $viewModel.showOutput)
        }
        .confirmationDialog(
            L10n.confirmUninstallTitle,
            isPresented: $viewModel.showUninstallConfirm,
            titleVisibility: .visible
        ) {
            Button(L10n.uninstall, role: .destructive) {
                viewModel.confirmUninstall()
            }
            Button(L10n.cancel, role: .cancel) {
                viewModel.cancelUninstall()
            }
        } message: {
            if viewModel.isLoadingDependents {
                Text(L10n.checkingDependents)
            } else if let pkg = viewModel.pendingUninstall {
                if viewModel.uninstallWithZap {
                    Text(String(format: L10n.confirmZap, pkg.name))
                } else if viewModel.uninstallDependents.isEmpty {
                    Text(String(format: L10n.confirmUninstallNoDeps, pkg.name))
                } else {
                    Text(String(format: L10n.confirmUninstallWithDeps, pkg.name, viewModel.uninstallDependents.joined(separator: ", ")))
                }
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            TextField(L10n.searchPackages, text: $searchField)
                .textFieldStyle(.roundedBorder)
                .onChange(of: searchField) { _, newValue in
                    viewModel.scheduleSearch(query: newValue)
                }
                .onSubmit {
                    viewModel.searchQuery = searchField
                    Task { await viewModel.search() }
                }

            Button(L10n.cancel) {
                viewModel.cancelSearch()
            }
            .opacity(viewModel.isSearching ? 1 : 0)
            .disabled(!viewModel.isSearching)
            .allowsHitTesting(viewModel.isSearching)

            Button(L10n.search) {
                viewModel.searchQuery = searchField
                Task { await viewModel.search() }
            }
            .disabled(searchField.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isSearching)
        }
        .frame(minHeight: 28)
    }

    private var resultsSidebar: some View {
        List(viewModel.results, selection: $viewModel.selectedPackage) { pkg in
            SearchResultRow(package: pkg)
                .tag(pkg)
                .contentShape(Rectangle())
        }
        .listStyle(.sidebar)
        .frame(minWidth: 260)
        .onChange(of: viewModel.selectedPackage) { _, newPkg in
            if let pkg = newPkg {
                viewModel.selectPackage(pkg)
            }
        }
    }

    private var detailPane: some View {
        Group {
            if let pkg = viewModel.selectedPackage {
                PackageDetailView(
                    package: viewModel.detailPackage ?? pkg,
                    viewModel: viewModel,
                    isLoading: viewModel.isLoadingDetail,
                    showInstallIfMissing: true
                )
            } else {
                ContentUnavailableView(
                    L10n.selectPackage,
                    systemImage: "cube.box",
                    description: Text(L10n.searchPackages)
                )
            }
        }
    }
}

private struct SearchResultRow: View {
    let package: BrewPackage

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: package.isCask ? "app.dashed" : "terminal")
                .foregroundStyle(package.isCask ? .purple : .blue)
                .frame(width: 16)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(package.name)
                        .fontWeight(.medium)
                        .lineLimit(1)

                    if package.isInstalled {
                        Text(L10n.installed)
                            .font(.caption2)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.green.opacity(0.15))
                            .foregroundStyle(.green)
                            .cornerRadius(3)
                    }

                    if package.isOutdated {
                        Text(L10n.outdatedTag)
                            .font(.caption2)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.15))
                            .foregroundStyle(.orange)
                            .cornerRadius(3)
                    }
                }

                Text(package.desc ?? package.displayVersion)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
    }
}
