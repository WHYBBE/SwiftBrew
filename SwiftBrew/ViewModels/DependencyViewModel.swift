import SwiftUI
import Combine

enum DepFilter: String, CaseIterable {
    case all
    case formulae
    case casks
    case leaves

    var displayName: String {
        switch self {
        case .all: return L10n.all
        case .formulae: return L10n.formulae
        case .casks: return L10n.casks
        case .leaves: return L10n.leavesOnly
        }
    }
}

@MainActor
class DependencyViewModel: ObservableObject {
    @Published var roots: [DependencyNode] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var searchText = ""
    @Published var filteredRoots: [DependencyNode] = []
    @Published var filter: DepFilter = .all
    @Published private var leafNames: Set<String> = []

    let proxySettings: ProxySettings
    private let brewService = BrewService.shared
    private var changeObserver: NSObjectProtocol?

    init(proxySettings: ProxySettings) {
        self.proxySettings = proxySettings
        changeObserver = NotificationCenter.default.addObserver(
            forName: PackageChangeCenter.packagesDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.loadDependencies()
            }
        }
    }

    deinit {
        if let changeObserver {
            NotificationCenter.default.removeObserver(changeObserver)
        }
    }

    func loadDependencies() async {
        isLoading = true
        errorMessage = nil
        do {
            async let graph = brewService.getDependencyGraph(proxySettings: proxySettings)
            async let leaves = brewService.listLeaves(proxySettings: proxySettings)
            roots = try await graph
            leafNames = (try? await leaves) ?? []
            applyFilter()
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
    }

    func applyFilter() {
        var result = roots

        switch filter {
        case .all: break
        case .formulae: result = result.filter { !$0.isCask }
        case .casks: result = result.filter { $0.isCask }
        case .leaves:
            result = result.filter { leafNames.contains($0.name) }
        }

        if !searchText.isEmpty {
            result = result.filter { nodeMatches(node: $0, query: searchText) }
        }

        filteredRoots = result
    }

    private func nodeMatches(node: DependencyNode, query: String) -> Bool {
        if node.name.localizedCaseInsensitiveContains(query) { return true }
        return node.children.contains { nodeMatches(node: $0, query: query) }
    }
}
