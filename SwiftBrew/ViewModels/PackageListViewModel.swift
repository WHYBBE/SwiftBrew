import SwiftUI
import Combine

enum PackageFilter: String, CaseIterable {
    case all
    case formulae
    case casks

    var displayName: String {
        switch self {
        case .all: return L10n.all
        case .formulae: return L10n.formulae
        case .casks: return L10n.casks
        }
    }
}

@MainActor
class PackageListViewModel: ObservableObject {
    @Published var packages: [BrewPackage] = []
    @Published var filteredPackages: [BrewPackage] = []
    @Published var isLoading = false
    @Published var errorMessage: String?
    @Published var searchText = ""
    @Published var filter: PackageFilter = .all
    @Published var selectedPackage: BrewPackage?
    @Published var detailPackage: BrewPackage?
    @Published var isLoadingDetail = false
    @Published var isOperating = false
    @Published var operationOutput: String?
    @Published var showOutput = false

    private let brewService = BrewService.shared
    private var loadTask: Task<Void, Never>?
    private var opTask: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?

    @ObservedObject var proxySettings: ProxySettings
    @ObservedObject var appState: AppState

    init(proxySettings: ProxySettings, appState: AppState) {
        self.proxySettings = proxySettings
        self.appState = appState
    }

    func refresh() async {
        loadTask?.cancel()
        loadTask = Task {
            await loadPackages()
        }
        await loadTask?.value
    }

    func loadPackages() async {
        isLoading = true
        errorMessage = nil

        switch appState.listMode {
        case .fast:
            packages = brewService.getInstalledPackagesFast(proxySettings: proxySettings)
            applyFilter()
            isLoading = false
        case .precise:
            do {
                packages = try await brewService.getInstalledPackagesViaBrew(proxySettings: proxySettings)
                applyFilter()
            } catch is CancellationError {
                return
            } catch {
                errorMessage = error.localizedDescription
            }
            isLoading = false
        }
    }

    func selectPackage(_ pkg: BrewPackage) {
        selectedPackage = pkg
        detailPackage = pkg
        loadDetailIfNeeded(pkg)
    }

    private func loadDetailIfNeeded(_ pkg: BrewPackage) {
        guard pkg.desc == nil else {
            detailPackage = pkg
            return
        }
        detailTask?.cancel()
        detailTask = Task {
            isLoadingDetail = true
            do {
                if let enriched = try await brewService.enrichPackageDetails(pkg.name, isCask: pkg.isCask, proxySettings: proxySettings) {
                    detailPackage = enriched
                    if let idx = packages.firstIndex(where: { $0.name == pkg.name && $0.isCask == pkg.isCask }) {
                        packages[idx] = enriched
                    }
                    applyFilter()
                }
            } catch {
            }
            isLoadingDetail = false
        }
    }

    func applyFilter() {
        var result = packages

        switch filter {
        case .all: result.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        case .formulae: result = result.filter { !$0.isCask }
        case .casks: result = result.filter { $0.isCask }
        }

        if !searchText.isEmpty {
            result = result.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
        }

        filteredPackages = result
    }

    private func runOpStreaming(_ stream: BrewService.OutputStream) {
        isOperating = true
        var output = ""
        opTask = Task {
            do {
                for try await chunk in stream {
                    output += chunk
                }
                await brewService.invalidateCache()
                operationOutput = output
                showOutput = true
                await loadPackages()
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

    func install(_ name: String, isCask: Bool) {
        let stream = brewService.installStreaming(name: name, isCask: isCask, proxySettings: proxySettings)
        runOpStreaming(stream)
    }

    func uninstall(_ pkg: BrewPackage) {
        let stream = brewService.uninstallStreaming(name: pkg.name, isCask: pkg.isCask, proxySettings: proxySettings)
        runOpStreaming(stream)
    }

    func upgrade(_ pkg: BrewPackage) {
        let stream = brewService.upgradeStreaming(name: pkg.name, proxySettings: proxySettings)
        runOpStreaming(stream)
    }
}
