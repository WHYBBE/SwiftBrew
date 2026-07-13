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

            // Keep a stable content region so the search bar never jumps.
            ZStack {
                resultsList
                    .opacity(viewModel.results.isEmpty ? 0 : 1)
                    .allowsHitTesting(!viewModel.results.isEmpty && !viewModel.isSearching)

                if viewModel.isSearching {
                    ProgressView(L10n.searching)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background(Color(nsColor: .windowBackgroundColor).opacity(0.85))
                } else if viewModel.results.isEmpty {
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
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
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

            // Fixed slot so cancel appearing does not reflow the bar.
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

    private var resultsList: some View {
        Table(viewModel.results) {
            TableColumn(L10n.packages) { pkg in
                HStack {
                    Image(systemName: pkg.isCask ? "app.dashed" : "terminal")
                        .foregroundStyle(pkg.isCask ? .purple : .blue)
                        .frame(width: 16)
                    Text(pkg.name)
                        .lineLimit(1)
                }
            }
            .width(min: 140, ideal: 180)

            TableColumn(L10n.type) { pkg in
                Text(pkg.isCask ? L10n.cask : L10n.formula)
            }
            .width(80)

            TableColumn(L10n.description) { pkg in
                Text(pkg.desc ?? "-")
                    .lineLimit(1)
                    .foregroundStyle(pkg.desc == nil ? .secondary : .primary)
            }
            .width(min: 200)

            TableColumn(L10n.version) { pkg in
                Text(pkg.latestVersion ?? "-")
                    .lineLimit(1)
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
            .width(90)
        }
    }
}
