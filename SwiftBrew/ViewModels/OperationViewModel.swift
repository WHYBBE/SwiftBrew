import SwiftUI
import Combine

enum BrewOperation: String, CaseIterable {
    case update
    case upgrade
    case doctor

    var displayName: String {
        switch self {
        case .update: return L10n.opUpdate
        case .upgrade: return L10n.opUpgrade
        case .doctor: return L10n.opDoctor
        }
    }

    var subtitle: String {
        switch self {
        case .update: return L10n.opUpdateDesc
        case .upgrade: return L10n.opUpgradeDesc
        case .doctor: return L10n.opDoctorDesc
        }
    }

    var icon: String {
        switch self {
        case .update: return "arrow.triangle.2.circlepath"
        case .upgrade: return "arrow.up.circle"
        case .doctor: return "stethoscope"
        }
    }

    var color: Color {
        switch self {
        case .update: return .blue
        case .upgrade: return .green
        case .doctor: return .orange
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
        // Privacy & Security pane (users often fix app permissions here).
        if let url = URL(string: "x-apple.systempreferences:com.apple.settings.PrivacySecurity.extension") {
            NSWorkspace.shared.open(url)
        } else if let fallback = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy") {
            NSWorkspace.shared.open(fallback)
        }
    }
}
