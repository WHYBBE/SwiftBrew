import SwiftUI

struct PackageListView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var viewModel: PackageListViewModel

    init(proxySettings: ProxySettings, appState: AppState) {
        _viewModel = StateObject(wrappedValue: PackageListViewModel(proxySettings: proxySettings, appState: appState))
    }

    var body: some View {
        NavigationView {
            sidebar
            detailView
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button(action: {
                    Task { await viewModel.refresh() }
                }) {
                    Label(L10n.refresh, systemImage: "refresh")
                }
                .disabled(viewModel.isLoading)
            }
        }
        .task {
            await viewModel.loadPackages()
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

    private var sidebar: some View {
        VStack {
            Picker("", selection: $viewModel.filter) {
                ForEach(PackageFilter.allCases, id: \.self) { filter in
                    Text(filter.displayName).tag(filter)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal, 12)
            .padding(.top, 8)

            SearchBar(text: $viewModel.searchText)
                .onChange(of: viewModel.searchText) { _, _ in viewModel.applyFilter() }
                .onChange(of: viewModel.filter) { _, _ in viewModel.applyFilter() }
                .padding(.horizontal, 12)

            if viewModel.isLoading && viewModel.packages.isEmpty {
                ProgressView(L10n.loadingPackages)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                List(viewModel.filteredPackages, selection: $viewModel.selectedPackage) { pkg in
                    PackageRow(package: pkg, showTypeTag: viewModel.filter == .all)
                        .tag(pkg)
                }
                .listStyle(.sidebar)
                .onChange(of: viewModel.selectedPackage) { _, newPkg in
                    if let pkg = newPkg {
                        viewModel.selectPackage(pkg)
                    }
                }
            }
        }
        .frame(minWidth: 300)
    }

    private var detailView: some View {
        Group {
            if let pkg = viewModel.selectedPackage {
                PackageDetailView(package: viewModel.detailPackage ?? pkg, viewModel: viewModel, isLoading: viewModel.isLoadingDetail)
            } else {
                VStack(spacing: 8) {
                    Image(systemName: "cube.box")
                        .font(.system(size: 48))
                        .foregroundStyle(.secondary)
                    Text(L10n.selectPackage)
                        .font(.title2)
                        .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
    }
}

struct PackageRow: View {
    let package: BrewPackage
    let showTypeTag: Bool

    init(package: BrewPackage, showTypeTag: Bool = true) {
        self.package = package
        self.showTypeTag = showTypeTag
    }

    var body: some View {
        HStack {
            Image(systemName: package.isCask ? "app.dashed" : "terminal")
                .foregroundStyle(package.isCask ? .purple : .blue)
                .frame(width: 20)

            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(package.name)
                        .fontWeight(.medium)
                        .foregroundStyle(package.isOutdated ? .orange : .primary)

                    if package.isOutdated {
                        Text(L10n.outdatedTag)
                            .font(.caption2)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(Color.orange.opacity(0.15))
                            .foregroundStyle(.orange)
                            .cornerRadius(3)
                    }

                    if package.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }

                    if showTypeTag {
                        Text(package.isCask ? L10n.cask : L10n.formula)
                            .font(.caption2)
                            .padding(.horizontal, 4)
                            .padding(.vertical, 1)
                            .background(package.isCask ? Color.purple.opacity(0.12) : Color.blue.opacity(0.12))
                            .foregroundStyle(package.isCask ? .purple : .blue)
                            .cornerRadius(3)
                    }
                }
                Text(package.displayVersion)
                    .font(.caption)
                    .foregroundStyle(package.isOutdated ? .orange : .secondary)
            }
        }
    }
}
