import SwiftUI

struct DependencyTreeView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var viewModel: DependencyViewModel

    init(proxySettings: ProxySettings) {
        _viewModel = StateObject(wrappedValue: DependencyViewModel(proxySettings: proxySettings))
    }

    var body: some View {
        VStack(spacing: 0) {
            toolbarBar
                .padding(.horizontal, 12)
                .padding(.top, 8)
                .padding(.bottom, 4)

            if viewModel.isLoading {
                ProgressView(L10n.loadingDeps)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.filteredRoots.isEmpty && viewModel.searchText.isEmpty && !viewModel.isLoading {
                ContentUnavailableView(L10n.noDeps, systemImage: "tree", description: Text(L10n.noDepsDesc))
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading) {
                        ForEach(viewModel.filteredRoots) { root in
                            DepNodeRow(node: root, depth: 0)
                        }
                    }
                    .padding(12)
                }
            }
        }
        .task {
            await viewModel.loadDependencies()
        }
        .alert(L10n.error, isPresented: .constant(viewModel.errorMessage != nil), actions: {
            Button(L10n.ok) { viewModel.errorMessage = nil }
        }, message: {
            Text(viewModel.errorMessage ?? "")
        })
    }

    private var toolbarBar: some View {
        HStack(spacing: 8) {
            Picker("", selection: $viewModel.filter) {
                ForEach(DepFilter.allCases, id: \.self) { f in
                    Text(f.displayName).tag(f)
                }
            }
            .pickerStyle(.segmented)
            .frame(maxWidth: 320)
            .onChange(of: viewModel.filter) { _, _ in viewModel.applyFilter() }

            HStack(spacing: 4) {
                Image(systemName: "magnifyingglass")
                    .foregroundStyle(.secondary)
                TextField(L10n.searchDeps, text: $viewModel.searchText)
                    .textFieldStyle(.plain)
                    .onSubmit { viewModel.applyFilter() }
                    .onChange(of: viewModel.searchText) { _, _ in viewModel.applyFilter() }
                if !viewModel.searchText.isEmpty {
                    Button(action: { viewModel.searchText = ""; viewModel.applyFilter() }) {
                        Image(systemName: "xmark.circle.fill")
                            .foregroundStyle(.secondary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(5)
            .background(Color(nsColor: .controlBackgroundColor))
            .cornerRadius(6)

            if viewModel.isLoading {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button(action: { Task { await viewModel.loadDependencies() } }) {
                    Image(systemName: "refresh")
                }
                .buttonStyle(.borderless)
            }
        }
    }
}

struct DepNodeRow: View {
    let node: DependencyNode
    let depth: Int
    @State private var isExpanded = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) {
                if node.hasChildren {
                    Button(action: { withAnimation { isExpanded.toggle() } }) {
                        Image(systemName: isExpanded ? "chevron.down" : "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .frame(width: 12)
                    }
                    .buttonStyle(.plain)
                } else {
                    Spacer().frame(width: 12)
                }

                Image(systemName: node.isCask ? "app.dashed" : "terminal")
                    .foregroundStyle(node.isCask ? .purple : .blue)
                    .font(.caption)

                Text(node.name)
                    .fontWeight(.medium)

                if let v = node.version {
                    Text(v)
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }

                if !node.isCask {
                    Text(L10n.formula)
                        .font(.caption2)
                        .padding(.horizontal, 3)
                        .padding(.vertical, 0.5)
                        .background(Color.blue.opacity(0.1))
                        .foregroundStyle(.blue)
                        .cornerRadius(2)
                }

                if !node.systemDependencies.isEmpty && !isExpanded {
                    Text("+\(node.systemDependencies.count) " + L10n.systemDeps)
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }
            .padding(.vertical, 3)

            if isExpanded {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(node.children) { child in
                        DepNodeRow(node: child, depth: depth + 1)
                    }

                    if !node.systemDependencies.isEmpty {
                        HStack(spacing: 6) {
                            Spacer().frame(width: 12)
                            Image(systemName: "gearshape")
                                .foregroundStyle(.secondary)
                                .font(.caption2)
                            Text(node.systemDependencies.joined(separator: ", "))
                                .font(.caption2)
                                .foregroundStyle(.tertiary)
                        }
                        .padding(.vertical, 2)
                    }
                }
                .padding(.leading, 16)
            }
        }
    }
}
