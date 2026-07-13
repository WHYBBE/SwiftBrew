import SwiftUI
import Combine

enum BrewOperation: String, CaseIterable {
    case update
    case upgrade
    case doctor
    case cleanup
    case leaves
    case autoremove
    case missing

    var displayName: String {
        switch self {
        case .update: return L10n.opUpdate
        case .upgrade: return L10n.opUpgrade
        case .doctor: return L10n.opDoctor
        case .cleanup: return L10n.opCleanup
        case .leaves: return L10n.opLeaves
        case .autoremove: return L10n.opAutoremove
        case .missing: return L10n.opMissing
        }
    }

    var subtitle: String {
        switch self {
        case .update: return L10n.opUpdateDesc
        case .upgrade: return L10n.opUpgradeDesc
        case .doctor: return L10n.opDoctorDesc
        case .cleanup: return L10n.opCleanupDesc
        case .leaves: return L10n.opLeavesDesc
        case .autoremove: return L10n.opAutoremoveDesc
        case .missing: return L10n.opMissingDesc
        }
    }

    var icon: String {
        switch self {
        case .update: return "arrow.triangle.2.circlepath"
        case .upgrade: return "arrow.up.circle"
        case .doctor: return "stethoscope"
        case .cleanup: return "trash"
        case .leaves: return "leaf"
        case .autoremove: return "scissors"
        case .missing: return "exclamationmark.triangle"
        }
    }

    var color: Color {
        switch self {
        case .update: return .blue
        case .upgrade: return .green
        case .doctor: return .orange
        case .cleanup: return .purple
        case .leaves: return .mint
        case .autoremove: return .red
        case .missing: return .yellow
        }
    }
}

@MainActor
class OperationViewModel: ObservableObject {
    @Published var runningOp: BrewOperation?
    @Published var outputText: String = ""
    @Published var errorMessage: String?

    @Published var verboseOutput = false
    @Published var greedyUpgrade = false
    @Published var cleanupDryRun = true
    @Published var autoremoveDryRun = true

    @Published var outdatedPackages: [OutdatedPackage] = []
    @Published var selectedForUpgrade: Set<String> = []
    @Published var isLoadingOutdated = false

    @Published var hasAppPermission = true

    let proxySettings: ProxySettings
    private let brewService = BrewService.shared
    private var currentTask: Task<Void, Never>?
    private var changeObserver: NSObjectProtocol?

    init(proxySettings: ProxySettings) {
        self.proxySettings = proxySettings
        changeObserver = NotificationCenter.default.addObserver(
            forName: PackageChangeCenter.packagesDidChange,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                await self?.loadOutdated()
            }
        }
    }

    deinit {
        if let changeObserver {
            NotificationCenter.default.removeObserver(changeObserver)
        }
    }

    func checkPermission() {
        hasAppPermission = AppPermissionChecker.shared.hasAppManagementPermission
    }

    var caskPackages: [OutdatedPackage] {
        outdatedPackages.filter(\.isCask)
    }

    var formulaPackages: [OutdatedPackage] {
        outdatedPackages.filter { !$0.isCask }
    }

    private func runStreaming(_ stream: BrewService.OutputStream, prefix: String = "", onSuccess: @escaping () -> Void) {
        currentTask = Task {
            if !prefix.isEmpty {
                outputText += prefix
            }
            do {
                for try await chunk in stream {
                    outputText += chunk
                }
                await brewService.invalidateCache()
                PackageChangeCenter.post()
                onSuccess()
            } catch is CancellationError {
                outputText += "\n[Cancelled]"
            } catch let error as BrewError {
                if case .cancelled = error {
                    outputText += "\n[Cancelled]"
                } else {
                    errorMessage = error.localizedDescription
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            runningOp = nil
        }
    }

    func execute(_ op: BrewOperation) {
        guard runningOp == nil else { return }
        runningOp = op
        outputText = ""
        errorMessage = nil

        let verbose = verboseOutput
        let greedy = greedyUpgrade
        let hasPermission = hasAppPermission
        let caskNames = Set(caskPackages.map(\.name))

        switch op {
        case .update:
            let stream = brewService.updateBrewStreaming(proxySettings: proxySettings, verbose: verbose)
            runStreaming(stream) {
                Task { await self.loadOutdated() }
            }

        case .upgrade:
            var prefix = ""
            if !hasPermission && !caskNames.isEmpty {
                prefix = "⚠️ " + L10n.permissionDesc + "\n\n"
            }
            let stream = brewService.upgradeAllStreaming(proxySettings: proxySettings, greedy: greedy, verbose: verbose)
            runStreaming(stream, prefix: prefix) {
                Task { await self.loadOutdated() }
            }

        case .doctor:
            let stream = brewService.doctorStreaming(proxySettings: proxySettings, verbose: verbose)
            runStreaming(stream) { }

        case .cleanup:
            let stream = brewService.cleanupStreaming(
                proxySettings: proxySettings,
                dryRun: cleanupDryRun,
                verbose: verbose
            )
            runStreaming(stream) { }

        case .leaves:
            let stream = brewService.leavesStreaming(proxySettings: proxySettings)
            runStreaming(stream) { }

        case .autoremove:
            let stream = brewService.autoremoveStreaming(
                proxySettings: proxySettings,
                dryRun: autoremoveDryRun
            )
            runStreaming(stream) {
                Task { await self.loadOutdated() }
            }

        case .missing:
            let stream = brewService.missingStreaming(proxySettings: proxySettings)
            runStreaming(stream) { }
        }
    }

    func pinSelected() {
        let names = selectedForUpgrade.sorted().filter { name in
            outdatedPackages.contains { $0.name == name && !$0.isCask && !$0.pinned }
        }
        guard runningOp == nil, !names.isEmpty else { return }
        runningOp = .update
        outputText = ""
        errorMessage = nil
        // pin one-by-one in a single stream sequence is awkward; pin first then rest via sequential tasks
        currentTask = Task {
            for name in names {
                outputText += "$ brew pin \(name)\n"
                let stream = brewService.pinStreaming(name: name, proxySettings: proxySettings)
                do {
                    for try await chunk in stream {
                        outputText += chunk
                    }
                } catch {
                    errorMessage = error.localizedDescription
                    runningOp = nil
                    return
                }
            }
            await brewService.invalidateCache()
            PackageChangeCenter.post()
            selectedForUpgrade.removeAll()
            await loadOutdated()
            runningOp = nil
        }
    }

    func unpinSelected() {
        let names = selectedForUpgrade.sorted().filter { name in
            outdatedPackages.contains { $0.name == name && !$0.isCask && $0.pinned }
        }
        guard runningOp == nil, !names.isEmpty else { return }
        runningOp = .update
        outputText = ""
        errorMessage = nil
        currentTask = Task {
            for name in names {
                outputText += "$ brew unpin \(name)\n"
                let stream = brewService.unpinStreaming(name: name, proxySettings: proxySettings)
                do {
                    for try await chunk in stream {
                        outputText += chunk
                    }
                } catch {
                    errorMessage = error.localizedDescription
                    runningOp = nil
                    return
                }
            }
            await brewService.invalidateCache()
            PackageChangeCenter.post()
            selectedForUpgrade.removeAll()
            await loadOutdated()
            runningOp = nil
        }
    }

    func upgradeSelected() {
        guard runningOp == nil, !selectedForUpgrade.isEmpty else { return }

        var names = selectedForUpgrade.sorted()

        if !hasAppPermission {
            let caskNames = Set(caskPackages.map(\.name))
            let caskInSelection = names.filter { caskNames.contains($0) }
            if !caskInSelection.isEmpty {
                names = names.filter { !caskNames.contains($0) }
                if names.isEmpty {
                    errorMessage = L10n.permissionDesc
                    return
                }
            }
        }

        runningOp = .upgrade
        outputText = ""
        errorMessage = nil

        var prefix = ""
        if !hasAppPermission {
            let skipped = selectedForUpgrade.sorted().filter { Set(caskPackages.map(\.name)).contains($0) }
            if !skipped.isEmpty {
                prefix = "⚠️ " + L10n.permissionDesc + "\nSkipped casks: " + skipped.joined(separator: ", ") + "\n\n"
            }
        }

        let stream = brewService.upgradeSelectedStreaming(
            names: names, greedy: greedyUpgrade, verbose: verboseOutput, proxySettings: proxySettings
        )
        runStreaming(stream, prefix: prefix) {
            self.selectedForUpgrade.removeAll()
            Task { await self.loadOutdated() }
        }
    }

    func loadOutdated() async {
        isLoadingOutdated = true
        do {
            outdatedPackages = try await brewService.getOutdatedPackages(proxySettings: proxySettings, greedy: greedyUpgrade)
            if !hasAppPermission {
                let caskNames = Set(caskPackages.map(\.name))
                selectedForUpgrade = selectedForUpgrade.subtracting(caskNames)
            }
            let existingNames = Set(outdatedPackages.map(\.name))
            selectedForUpgrade = selectedForUpgrade.intersection(existingNames)
        } catch {
            outdatedPackages = []
        }
        isLoadingOutdated = false
    }

    func toggleSelection(_ name: String) {
        guard hasAppPermission || !outdatedPackages.contains(where: { $0.name == name && $0.isCask }) else {
            return
        }
        if selectedForUpgrade.contains(name) {
            selectedForUpgrade.remove(name)
        } else {
            selectedForUpgrade.insert(name)
        }
    }

    func selectAll() {
        if hasAppPermission {
            selectedForUpgrade = Set(outdatedPackages.map(\.name))
        } else {
            selectedForUpgrade = Set(formulaPackages.map(\.name))
        }
    }

    func deselectAll() {
        selectedForUpgrade.removeAll()
    }

    func cancel() {
        currentTask?.cancel()
        currentTask = nil
        Task {
            await brewService.cancelAll()
        }
        runningOp = nil
    }

    func clearOutput() {
        outputText = ""
        errorMessage = nil
    }

    func openSystemSettings() {
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension") {
            NSWorkspace.shared.open(url)
        } else if let fallback = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy") {
            NSWorkspace.shared.open(fallback)
        }
    }
}
