import SwiftUI
import Combine

@MainActor
class SearchViewModel: ObservableObject, PackageActions {
    @Published var searchQuery = ""
    @Published var results: [BrewPackage] = []
    @Published var isSearching = false
    @Published var errorMessage: String?
    @Published var operationOutput: String?
    @Published var showOutput = false
    @Published var isOperating = false

    @Published var selectedPackage: BrewPackage?
    @Published var detailPackage: BrewPackage?
    @Published var isLoadingDetail = false

    @Published var showUninstallConfirm = false
    @Published var pendingUninstall: BrewPackage?
    @Published var uninstallDependents: [String] = []
    @Published var isLoadingDependents = false
    @Published var uninstallWithZap = false

    private let brewService = BrewService.shared
    private var searchTask: Task<Void, Never>?
    private var debounceTask: Task<Void, Never>?
    private var opTask: Task<Void, Never>?
    private var detailTask: Task<Void, Never>?
    private var changeObserver: NSObjectProtocol?

    /// Snapshot of locally installed packages for install-state merge.
    private var installedByID: [String: BrewPackage] = [:]

    let proxySettings: ProxySettings

    init(proxySettings: ProxySettings) {
        self.proxySettings = proxySettings
        changeObserver = NotificationCenter.default.addObserver(
            forName: PackageChangeCenter.packagesDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.refreshInstalledSnapshot()
                self?.reapplyInstallStateToResults()
            }
        }
    }

    deinit {
        if let changeObserver {
            NotificationCenter.default.removeObserver(changeObserver)
        }
    }

    func prepare() async {
        await refreshInstalledSnapshot()
    }

    private func refreshInstalledSnapshot() async {
        let installed = (try? await brewService.getInstalledPackages(
            proxySettings: proxySettings,
            mode: .fast,
            force: false
        )) ?? brewService.getInstalledPackagesFast(proxySettings: proxySettings)
        installedByID = Dictionary(uniqueKeysWithValues: installed.map { ($0.id, $0) })
    }

    private func mergeInstallState(_ packages: [BrewPackage]) -> [BrewPackage] {
        packages.map { pkg in
            pkg.withLocalInstallState(from: installedByID[pkg.id])
        }
    }

    private func reapplyInstallStateToResults() {
        results = sortSearchResults(mergeInstallState(results))
        if let selected = selectedPackage {
            let merged = selected.withLocalInstallState(from: installedByID[selected.id])
            selectedPackage = merged
            if detailPackage?.id == merged.id {
                detailPackage = merged.withLocalInstallState(from: installedByID[merged.id])
                if let detail = detailPackage, detail.desc != nil {
                    detailPackage = detail.withLocalInstallState(from: installedByID[detail.id]).mergingDetails(from: detail)
                }
            }
        }
    }

    /// Installed packages first, then outdated, then alphabetical.
    private func sortSearchResults(_ packages: [BrewPackage]) -> [BrewPackage] {
        packages.sorted { a, b in
            if a.isInstalled != b.isInstalled { return a.isInstalled && !b.isInstalled }
            if a.isOutdated != b.isOutdated { return a.isOutdated && !b.isOutdated }
            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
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
            selectedPackage = nil
            detailPackage = nil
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
            if installedByID.isEmpty {
                await refreshInstalledSnapshot()
            }
            do {
                let next = try await brewService.searchPackages(query: query, proxySettings: proxySettings)
                guard !Task.isCancelled else { return }
                let merged = sortSearchResults(mergeInstallState(next))
                results = merged
                // Preserve selection if still present
                if let selected = selectedPackage,
                   let match = merged.first(where: { $0.id == selected.id }) {
                    selectPackage(match)
                } else {
                    selectedPackage = nil
                    detailPackage = nil
                }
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

    func selectPackage(_ pkg: BrewPackage) {
        let merged = pkg.withLocalInstallState(from: installedByID[pkg.id])
        selectedPackage = merged
        detailPackage = merged
        loadDetailIfNeeded(merged)
    }

    private func loadDetailIfNeeded(_ pkg: BrewPackage) {
        guard pkg.desc == nil || pkg.dependencies.isEmpty else {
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
                    let merged = enriched.withLocalInstallState(from: installedByID[enriched.id])
                    detailPackage = merged
                    if let idx = results.firstIndex(where: { $0.id == pkg.id }) {
                        results[idx] = merged
                    }
                    if selectedPackage?.id == pkg.id {
                        selectedPackage = merged
                    }
                }
            } catch {
            }
            isLoadingDetail = false
        }
    }

    // MARK: - PackageActions

    func install(_ name: String, isCask: Bool) {
        runOpStreaming(brewService.installStreaming(name: name, isCask: isCask, proxySettings: proxySettings))
    }

    func install(_ pkg: BrewPackage) {
        install(pkg.name, isCask: pkg.isCask)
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
        runOpStreaming(brewService.uninstallStreaming(
            name: pkg.name,
            isCask: pkg.isCask,
            zap: zap,
            proxySettings: proxySettings
        ))
    }

    func cancelUninstall() {
        showUninstallConfirm = false
        pendingUninstall = nil
        uninstallDependents = []
        isLoadingDependents = false
        uninstallWithZap = false
    }

    func upgrade(_ pkg: BrewPackage, greedy: Bool = false) {
        runOpStreaming(brewService.upgradeStreaming(
            name: pkg.name,
            greedy: greedy || pkg.isCask,
            proxySettings: proxySettings
        ))
    }

    func reinstall(_ pkg: BrewPackage) {
        runOpStreaming(brewService.reinstallStreaming(name: pkg.name, isCask: pkg.isCask, proxySettings: proxySettings))
    }

    func pin(_ pkg: BrewPackage) {
        guard !pkg.isCask else { return }
        runOpStreaming(brewService.pinStreaming(name: pkg.name, proxySettings: proxySettings))
    }

    func unpin(_ pkg: BrewPackage) {
        guard !pkg.isCask else { return }
        runOpStreaming(brewService.unpinStreaming(name: pkg.name, proxySettings: proxySettings))
    }

    func link(_ pkg: BrewPackage, force: Bool = true) {
        guard !pkg.isCask else { return }
        runOpStreaming(brewService.linkStreaming(name: pkg.name, force: force, proxySettings: proxySettings))
    }

    func unlink(_ pkg: BrewPackage) {
        guard !pkg.isCask else { return }
        runOpStreaming(brewService.unlinkStreaming(name: pkg.name, proxySettings: proxySettings))
    }

    func loadUses(for pkg: BrewPackage) async -> [String] {
        guard !pkg.isCask else { return [] }
        return (try? await brewService.usesInstalled(
            name: pkg.name,
            recursive: false,
            proxySettings: proxySettings
        )) ?? []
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
                await refreshInstalledSnapshot()
                reapplyInstallStateToResults()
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

private extension BrewPackage {
    /// Prefer non-nil detail fields from `other` while keeping install flags from self.
    func mergingDetails(from other: BrewPackage) -> BrewPackage {
        BrewPackage(
            name: name,
            fullName: other.fullName.isEmpty ? fullName : other.fullName,
            desc: other.desc ?? desc,
            homepage: other.homepage ?? homepage,
            installedVersion: installedVersion,
            latestVersion: other.latestVersion ?? latestVersion,
            isOutdated: isOutdated,
            isInstalled: isInstalled,
            isCask: isCask,
            isPinned: isPinned,
            tap: other.tap ?? tap,
            license: other.license ?? license,
            dependencies: other.dependencies.isEmpty ? dependencies : other.dependencies,
            buildDependencies: other.buildDependencies.isEmpty ? buildDependencies : other.buildDependencies,
            aliases: other.aliases.isEmpty ? aliases : other.aliases,
            kegOnly: kegOnly || other.kegOnly
        )
    }
}
