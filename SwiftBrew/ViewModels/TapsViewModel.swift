import SwiftUI
import Combine

@MainActor
class TapsViewModel: ObservableObject {
    @Published var taps: [BrewTapInfo] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var isOperating = false
    @Published var operationOutput: String?
    @Published var showOutput = false
    @Published var newTapName = ""
    @Published var searchText = ""

    let proxySettings: ProxySettings
    private let brewService = BrewService.shared
    private var opTask: Task<Void, Never>?
    private var changeObserver: NSObjectProtocol?

    init(proxySettings: ProxySettings) {
        self.proxySettings = proxySettings
        changeObserver = NotificationCenter.default.addObserver(
            forName: PackageChangeCenter.packagesDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.load()
            }
        }
    }

    deinit {
        if let changeObserver {
            NotificationCenter.default.removeObserver(changeObserver)
        }
    }

    var filtered: [BrewTapInfo] {
        guard !searchText.isEmpty else { return taps }
        return taps.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        do {
            taps = try await brewService.listTaps(proxySettings: proxySettings)
        } catch {
            errorMessage = error.localizedDescription
            taps = []
        }
        isLoading = false
    }

    func addTap() {
        let name = newTapName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        runStream(brewService.tapStreaming(name: name, proxySettings: proxySettings)) {
            self.newTapName = ""
        }
    }

    func removeTap(_ tap: BrewTapInfo) {
        // Keep core/cask protected
        if tap.name == "homebrew/core" || tap.name == "homebrew/cask" {
            errorMessage = L10n.cannotUntapOfficial
            return
        }
        runStream(brewService.untapStreaming(name: tap.name, proxySettings: proxySettings))
    }

    private func runStream(_ stream: BrewService.OutputStream, onSuccess: (() -> Void)? = nil) {
        isOperating = true
        var output = ""
        opTask = Task {
            do {
                for try await chunk in stream {
                    output += chunk
                }
                await brewService.invalidateCache()
                PackageChangeCenter.post()
                operationOutput = output
                if !output.isEmpty { showOutput = true }
                onSuccess?()
                await load()
            } catch is CancellationError {
            } catch let error as BrewError {
                if case .cancelled = error {} else {
                    errorMessage = error.localizedDescription
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isOperating = false
        }
    }
}
