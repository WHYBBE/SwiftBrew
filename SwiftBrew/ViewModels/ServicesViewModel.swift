import SwiftUI
import Combine

@MainActor
class ServicesViewModel: ObservableObject {
    @Published var services: [BrewServiceItem] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var isOperating = false
    @Published var operationOutput: String?
    @Published var showOutput = false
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

    var filtered: [BrewServiceItem] {
        guard !searchText.isEmpty else { return services }
        return services.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
    }

    func load() async {
        isLoading = true
        errorMessage = nil
        do {
            services = try await brewService.listServices(proxySettings: proxySettings)
        } catch {
            errorMessage = error.localizedDescription
            services = []
        }
        isLoading = false
    }

    func start(_ item: BrewServiceItem) {
        runStream(brewService.serviceStartStreaming(name: item.name, proxySettings: proxySettings))
    }

    func stop(_ item: BrewServiceItem) {
        runStream(brewService.serviceStopStreaming(name: item.name, proxySettings: proxySettings))
    }

    func restart(_ item: BrewServiceItem) {
        runStream(brewService.serviceRestartStreaming(name: item.name, proxySettings: proxySettings))
    }

    private func runStream(_ stream: BrewService.OutputStream) {
        isOperating = true
        var output = ""
        opTask = Task {
            do {
                for try await chunk in stream {
                    output += chunk
                }
                operationOutput = output
                if !output.isEmpty { showOutput = true }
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
