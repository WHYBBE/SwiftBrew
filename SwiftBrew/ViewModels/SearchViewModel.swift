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
    private var debounceTask: Task<Void, Never>?
    private var opTask: Task<Void, Never>?

    let proxySettings: ProxySettings

    init(proxySettings: ProxySettings) {
        self.proxySettings = proxySettings
    }

    /// Debounced search while typing (450ms). Submit still calls `search()` immediately.
    func scheduleSearch(query: String) {
        searchQuery = query
        debounceTask?.cancel()
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            searchTask?.cancel()
            searchTask = nil
            isSearching = false
            results = []
            return
        }
        debounceTask = Task {
            try? await Task.sleep(nanoseconds: 450_000_000)
            guard !Task.isCancelled else { return }
            await search()
        }
    }

    func search() async {
        let query = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !query.isEmpty else { return }
        searchTask?.cancel()
        searchTask = Task {
            isSearching = true
            errorMessage = nil
            // Keep previous results visible under the loading overlay until new data arrives.
            do {
                let next = try await brewService.searchPackages(query: query, proxySettings: proxySettings)
                guard !Task.isCancelled else { return }
                results = next
            } catch is CancellationError {
                return
            } catch {
                if !Task.isCancelled {
                    errorMessage = error.localizedDescription
                }
            }
            if !Task.isCancelled {
                isSearching = false
            }
        }
        await searchTask?.value
    }

    func cancelSearch() {
        debounceTask?.cancel()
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
                PackageChangeCenter.post()
                operationOutput = output
                showOutput = true
            } catch is CancellationError {
                if !output.isEmpty {
                    operationOutput = output + "\n[Cancelled]"
                    showOutput = true
                }
            } catch let error as BrewError {
                if case .cancelled = error {
                    if !output.isEmpty {
                        operationOutput = output + "\n[Cancelled]"
                        showOutput = true
                    }
                } else {
                    errorMessage = error.localizedDescription
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isOperating = false
        }
    }
}
