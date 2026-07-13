import SwiftUI
import Combine

enum PackageFilter: String, CaseIterable {
    case all
    case formulae
    case casks
    case outdated

    var displayName: String {
        switch self {
        case .all: return L10n.all
        case .formulae: return L10n.formulae
        case .casks: return L10n.casks
        case .outdated: return L10n.outdated
        }
    }
}

@MainActor
class PackageListViewModel: ObservableObject, PackageActions {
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

    @Published var showUninstallConfirm = false
    @Published var pendingUninstall: BrewPackage?
    @Published var uninstallDependents: [String] = []
    @Published var isLoadingDependents = false
    @Published var uninstallWithZap = false

    private let brewService = BrewService.shared
    private var loadTask: Task<Void, Never>?
    private var opTask: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?
    private var changeObserver: NSObjectProtocol?

    let proxySettings: ProxySettings
    let appState: AppState

    init(proxySettings: ProxySettings, appState: AppState) {
        self.proxySettings = proxySettings
        self.appState = appState
        changeObserver = NotificationCenter.default.addObserver(
            forName: PackageChangeCenter.packagesDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.loadPackages(force: true)
            }
        }
    }

    deinit {
        if let changeObserver {
            NotificationCenter.default.removeObserver(changeObserver)
        }
    }

    func refresh() async {
        loadTask?.cancel()
        loadTask = Task {
            await loadPackages(force: true)
        }
        await loadTask?.value
    }

    func loadPackages(force: Bool = false) async {
        isLoading = true
        errorMessage = nil

        do {
            packages = try await brewService.getInstalledPackages(
                proxySettings: proxySettings,
                mode: appState.listMode,
                force: force
            )
            applyFilter()
            if let selected = selectedPackage,
               let match = packages.first(where: { $0.id == selected.id }) {
                selectedPackage = match
                // Preserve enriched detail when still on the same package
                if detailPackage?.id != match.id || detailPackage?.desc == nil {
                    detailPackage = match
                }
            }
        } catch is CancellationError {
            return
        } catch {
            errorMessage = error.localizedDescription
        }
        isLoading = false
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
                if let enriched = try await brewService.enrichPackageDetails(
                    pkg.name,
                    isCask: pkg.isCask,
                    proxySettings: proxySettings
                ) {
                    detailPackage = enriched
                    if let idx = packages.firstIndex(where: { $0.id == pkg.id }) {
                        packages[idx] = enriched
                    }
                    if selectedPackage?.id == pkg.id {
                        selectedPackage = enriched
                    }
                    applyFilter()
                } else {
                    errorMessage = L10n.detailLoadFailed
                }
            } catch is CancellationError {
            } catch {
                errorMessage = error.localizedDescription
            }
            isLoadingDetail = false
        }
    }

    func applyFilter() {
        var result = packages

        switch filter {
        case .all: break
        case .formulae: result = result.filter { !$0.isCask }
        case .casks: result = result.filter { $0.isCask }
        case .outdated: result = result.filter(\.isOutdated)
        }

        if !searchText.isEmpty {
            result = result.filter { $0.name.localizedCaseInsensitiveContains(searchText) }
        }

        result.sort { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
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
                PackageChangeCenter.post()
                operationOutput = output
                showOutput = true
                await loadPackages(force: true)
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

    func install(_ name: String, isCask: Bool) {
        let stream = brewService.installStreaming(name: name, isCask: isCask, proxySettings: proxySettings)
        runOpStreaming(stream)
    }

    func requestUninstall(_ pkg: BrewPackage, zap: Bool = false) {
        pendingUninstall = pkg
        uninstallWithZap = zap
        uninstallDependents = []
        showUninstallConfirm = true
        isLoadingDependents = true
        Task {
            if !pkg.isCask {
                uninstallDependents = (try? await brewService.usesInstalled(
                    name: pkg.name,
                    recursive: true,
                    proxySettings: proxySettings
                )) ?? []
            } else {
                uninstallDependents = []
            }
            isLoadingDependents = false
        }
    }

    func confirmUninstall() {
        guard let pkg = pendingUninstall else { return }
        let zap = uninstallWithZap
        showUninstallConfirm = false
        pendingUninstall = nil
        uninstallDependents = []
        uninstallWithZap = false
        let stream = brewService.uninstallStreaming(
            name: pkg.name,
            isCask: pkg.isCask,
            zap: zap,
            proxySettings: proxySettings
        )
        runOpStreaming(stream)
    }

    func cancelUninstall() {
        showUninstallConfirm = false
        pendingUninstall = nil
        uninstallDependents = []
        isLoadingDependents = false
        uninstallWithZap = false
    }

    /// Load reverse dependencies for detail view.
    func loadUses(for pkg: BrewPackage) async -> [String] {
        guard !pkg.isCask else { return [] }
        return (try? await brewService.usesInstalled(
            name: pkg.name,
            recursive: false,
            proxySettings: proxySettings
        )) ?? []
    }

    func upgrade(_ pkg: BrewPackage, greedy: Bool = false) {
        let stream = brewService.upgradeStreaming(
            name: pkg.name,
            greedy: greedy || pkg.isCask,
            proxySettings: proxySettings
        )
        runOpStreaming(stream)
    }

    func link(_ pkg: BrewPackage, force: Bool = true) {
        guard !pkg.isCask else { return }
        let stream = brewService.linkStreaming(name: pkg.name, force: force, proxySettings: proxySettings)
        runOpStreaming(stream)
    }

    func unlink(_ pkg: BrewPackage) {
        guard !pkg.isCask else { return }
        let stream = brewService.unlinkStreaming(name: pkg.name, proxySettings: proxySettings)
        runOpStreaming(stream)
    }

    func reinstall(_ pkg: BrewPackage) {
        let stream = brewService.reinstallStreaming(name: pkg.name, isCask: pkg.isCask, proxySettings: proxySettings)
        runOpStreaming(stream)
    }

    func pin(_ pkg: BrewPackage) {
        guard !pkg.isCask else { return }
        let stream = brewService.pinStreaming(name: pkg.name, proxySettings: proxySettings)
        runOpStreaming(stream)
    }

    func unpin(_ pkg: BrewPackage) {
        guard !pkg.isCask else { return }
        let stream = brewService.unpinStreaming(name: pkg.name, proxySettings: proxySettings)
        runOpStreaming(stream)
    }

    func cancelOperation() {
        opTask?.cancel()
        opTask = nil
        Task {
            await brewService.cancelAll()
        }
        isOperating = false
    }
}
