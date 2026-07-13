import SwiftUI

struct SearchView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var viewModel: SearchViewModel

    init(proxySettings: ProxySettings) {
        _viewModel = StateObject(wrappedValue: SearchViewModel(proxySettings: proxySettings))
    }

    @State private var searchField = ""
    /// Keep sidebar width stable; never collapse the column.
    @State private var columnVisibility = NavigationSplitViewVisibility.all

    var body: some View {
        VStack(spacing: 0) {
            searchBar
                .padding()

            Divider()

            NavigationSplitView(columnVisibility: $columnVisibility) {
                resultsSidebar
                    .navigationSplitViewColumnWidth(min: 260, ideal: 300, max: 420)
            } detail: {
                detailPane
            }
            .navigationSplitViewStyle(.balanced)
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
        .uninstallConfirm(
            isPresented: $viewModel.showUninstallConfirm,
            isLoadingDependents: viewModel.isLoadingDependents,
            pendingPackage: viewModel.pendingUninstall,
            dependents: viewModel.uninstallDependents,
            withZap: viewModel.uninstallWithZap,
            onConfirm: { viewModel.confirmUninstall() },
            onCancel: { viewModel.cancelUninstall() }
        )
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

            // Fixed width slot so cancel does not reflow the bar.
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
        VStack(spacing: 0) {
            if viewModel.isSearching {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(L10n.searching)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                Divider()
            }

            if viewModel.results.isEmpty {
                sidebarEmptyState
            } else {
                List(viewModel.results, selection: $viewModel.selectedPackage) { pkg in
                    SearchResultRow(package: pkg)
                        .tag(pkg)
                        .contentShape(Rectangle())
                }
                .listStyle(.sidebar)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(Color(nsColor: .controlBackgroundColor))
        .onChange(of: viewModel.selectedPackage) { _, newPkg in
            if let pkg = newPkg {
                viewModel.selectPackage(pkg)
            }
        }
        // Force column to stay visible if the system tries to collapse it.
        .onChange(of: columnVisibility) { _, newValue in
            if newValue != .all {
                columnVisibility = .all
            }
        }
    }

    private var sidebarEmptyState: some View {
        VStack(spacing: 10) {
            Spacer(minLength: 24)
            if viewModel.isSearching {
                ProgressView()
                    .controlSize(.regular)
            } else {
                Image(systemName: "magnifyingglass")
                    .font(.system(size: 28))
                    .foregroundStyle(.tertiary)
                if searchField.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    Text(L10n.searchPackages)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                } else {
                    Text(L10n.noResults)
                        .font(.callout.weight(.medium))
                    Text("\(L10n.noResultsDesc) \"\(searchField)\"")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }
            }
            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(16)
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
                    description: Text(L10n.searchDetailHint)
                )
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
