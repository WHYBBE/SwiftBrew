import SwiftUI
import Combine

@MainActor
class SearchViewModel: ObservableObject {
    @Published var searchQuery = ""
    @Published var results: [BrewPackage] = []
    @Published var isSearching = false
    @Published var errorMessage: String?
    @Published var operationOutput: String?
    @Published var showOutput = false
    @Published var isOperating = false

    private let brewService = BrewService.shared
    private var searchTask: Task<Void, Never>?

    private var opTask: Task<Void, Never>?

    @ObservedObject var proxySettings: ProxySettings

    init(proxySettings: ProxySettings) {
        self.proxySettings = proxySettings
    }

    func search() async {
        guard !searchQuery.isEmpty else { return }
        searchTask?.cancel()
        searchTask = Task {
            isSearching = true
            errorMessage = nil
            results = []
            defer { isSearching = false }

            do {
                results = try await brewService.searchPackages(query: searchQuery, proxySettings: proxySettings)
            } catch is CancellationError {
                return
            } catch {
                errorMessage = error.localizedDescription
            }
        }
        await searchTask?.value
    }

    func cancelSearch() {
        searchTask?.cancel()
        searchTask = nil
        isSearching = false
    }

    func install(_ pkg: BrewPackage) {
        isOperating = true
        var output = ""
        let stream = brewService.installStreaming(name: pkg.name, isCask: pkg.isCask, proxySettings: proxySettings)
        opTask = Task {
            do {
                for try await chunk in stream {
                    output += chunk
                }
                await brewService.invalidateCache()
                operationOutput = output
                showOutput = true
            } catch is CancellationError {
                if !output.isEmpty {
                    operationOutput = output + "\n[Cancelled]"
                    showOutput = true
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isOperating = false
        }
    }
}
