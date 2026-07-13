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

            if viewModel.isSearching {
                ProgressView(L10n.searching)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.results.isEmpty && !searchField.isEmpty {
                ContentUnavailableView(
                    L10n.noResults,
                    systemImage: "magnifyingglass",
                    description: Text("\(L10n.noResultsDesc) \"\(searchField)\"")
                )
            } else {
                resultsList
            }
        }
        .alert(L10n.error, isPresented: .constant(viewModel.errorMessage != nil), actions: {
            Button(L10n.ok) { viewModel.errorMessage = nil }
        }, message: {
            Text(viewModel.errorMessage ?? "")
        })
        .sheet(isPresented: $viewModel.showOutput) {
            OutputSheet(output: viewModel.operationOutput ?? "", isPresented: $viewModel.showOutput)
        }
    }

    private var searchBar: some View {
        HStack {
            TextField(L10n.searchPackages, text: $searchField)
                .textFieldStyle(.roundedBorder)
                .onChange(of: searchField) { _, newValue in
                    viewModel.scheduleSearch(query: newValue)
                }
                .onSubmit {
                    viewModel.searchQuery = searchField
                    Task { await viewModel.search() }
                }

            if viewModel.isSearching {
                Button(L10n.cancel) {
                    viewModel.cancelSearch()
                }
            }

            Button(L10n.search) {
                viewModel.searchQuery = searchField
                Task { await viewModel.search() }
            }
            .disabled(searchField.isEmpty || viewModel.isSearching)
        }
    }

    private var resultsList: some View {
        Table(viewModel.results) {
            TableColumn(L10n.packages) { pkg in
                HStack {
                    Image(systemName: pkg.isCask ? "app.dashed" : "terminal")
                        .foregroundStyle(pkg.isCask ? .purple : .blue)
                    Text(pkg.name)
                }
            }
            .width(min: 150)

            TableColumn(L10n.type) { pkg in
                Text(pkg.isCask ? L10n.cask : L10n.formula)
            }
            .width(80)

            TableColumn(L10n.description) { pkg in
                Text(pkg.desc ?? "-")
                    .lineLimit(2)
            }

            TableColumn(L10n.version) { pkg in
                Text(pkg.latestVersion ?? "-")
            }
            .width(100)

            TableColumn(L10n.actions) { pkg in
                Button(L10n.install) {
                    viewModel.install(pkg)
                }
                .buttonStyle(.borderedProminent)
                .controlSize(.small)
                .disabled(viewModel.isOperating)
            }
            .width(80)
        }
    }
}
