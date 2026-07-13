import SwiftUI

struct OperationsView: View {
    @EnvironmentObject var appState: AppState
    @StateObject private var viewModel: OperationViewModel

    init(proxySettings: ProxySettings) {
        _viewModel = StateObject(wrappedValue: OperationViewModel(proxySettings: proxySettings))
    }

    var body: some View {
        VStack(spacing: 0) {
            permissionBanner

            cardsSection
                .padding(.horizontal)
                .padding(.top)

            outdatedSection

            Divider()

            outputSection
        }
        .task {
            viewModel.checkPermission()
            await viewModel.loadOutdated()
        }
        .alert(L10n.error, isPresented: .constant(viewModel.errorMessage != nil), actions: {
            Button(L10n.ok) { viewModel.errorMessage = nil }
        }, message: {
            Text(viewModel.errorMessage ?? "")
        })
    }

    private var permissionBanner: some View {
        Group {
            if !viewModel.hasAppPermission {
                HStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.title3)
                        .foregroundStyle(.orange)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.permissionWarning)
                            .font(.headline)
                            .foregroundStyle(.orange)
                        Text(L10n.permissionDesc)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }

                    Spacer()

                    Button(action: { viewModel.openSystemSettings() }) {
                        Label(L10n.openSystemSettings, systemImage: "gear")
                            .font(.caption)
                    }
                    .buttonStyle(.bordered)
                }
                .padding(12)
                .background(.orange.opacity(0.08))
            }
        }
    }

    private var cardsSection: some View {
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                OperationCard(
                    operation: .update,
                    isRunning: viewModel.runningOp == .update,
                    isDisabled: viewModel.runningOp != nil,
                    onExecute: { viewModel.execute(.update) }
                )

                OperationCard(
                    operation: .upgrade,
                    isRunning: viewModel.runningOp == .upgrade,
                    isDisabled: viewModel.runningOp != nil,
                    onExecute: { viewModel.execute(.upgrade) },
                    extra: {
                        Toggle(L10n.greedy, isOn: $viewModel.greedyUpgrade)
                            .toggleStyle(.checkbox)
                            .font(.caption)
                            .onChange(of: viewModel.greedyUpgrade) { _, _ in
                                Task { await viewModel.loadOutdated() }
                            }
                    }
                )

                OperationCard(
                    operation: .doctor,
                    isRunning: viewModel.runningOp == .doctor,
                    isDisabled: viewModel.runningOp != nil,
                    onExecute: { viewModel.execute(.doctor) }
                )
            }

            HStack(spacing: 12) {
                OperationCard(
                    operation: .cleanup,
                    isRunning: viewModel.runningOp == .cleanup,
                    isDisabled: viewModel.runningOp != nil,
                    onExecute: { viewModel.execute(.cleanup) },
                    extra: {
                        Toggle(L10n.dryRun, isOn: $viewModel.cleanupDryRun)
                            .toggleStyle(.checkbox)
                            .font(.caption)
                    }
                )

                OperationCard(
                    operation: .leaves,
                    isRunning: viewModel.runningOp == .leaves,
                    isDisabled: viewModel.runningOp != nil,
                    onExecute: { viewModel.execute(.leaves) }
                )

                OperationCard(
                    operation: .autoremove,
                    isRunning: viewModel.runningOp == .autoremove,
                    isDisabled: viewModel.runningOp != nil,
                    onExecute: { viewModel.execute(.autoremove) },
                    extra: {
                        Toggle(L10n.dryRun, isOn: $viewModel.autoremoveDryRun)
                            .toggleStyle(.checkbox)
                            .font(.caption)
                    }
                )

                OperationCard(
                    operation: .missing,
                    isRunning: viewModel.runningOp == .missing,
                    isDisabled: viewModel.runningOp != nil,
                    onExecute: { viewModel.execute(.missing) }
                )
            }
        }
        .frame(maxWidth: .infinity)
    }

    private var outdatedSection: some View {
        Group {
            if !viewModel.outdatedPackages.isEmpty || viewModel.isLoadingOutdated {
                VStack(alignment: .leading, spacing: 0) {
                    HStack {
                        Text(L10n.upgradeList)
                            .font(.headline)
                            .padding(.horizontal, 16)
                            .padding(.top, 10)

                        Spacer()

                        if viewModel.runningOp == nil && !viewModel.outdatedPackages.isEmpty {
                            HStack(spacing: 8) {
                                Button(L10n.selectAll) { viewModel.selectAll() }
                                    .buttonStyle(.borderless)
                                    .font(.caption)

                                Button(L10n.deselectAll) { viewModel.deselectAll() }
                                    .buttonStyle(.borderless)
                                    .font(.caption)

                                Button(action: { viewModel.pinSelected() }) {
                                    Label(L10n.pin, systemImage: "pin")
                                        .font(.caption)
                                }
                                .buttonStyle(.bordered)
                                .disabled(viewModel.selectedForUpgrade.isEmpty)

                                Button(action: { viewModel.unpinSelected() }) {
                                    Label(L10n.unpin, systemImage: "pin.slash")
                                        .font(.caption)
                                }
                                .buttonStyle(.bordered)
                                .disabled(viewModel.selectedForUpgrade.isEmpty)

                                Button(action: { viewModel.upgradeSelected() }) {
                                    Label(L10n.upgradeSelected, systemImage: "arrow.up.circle")
                                        .font(.caption)
                                }
                                .buttonStyle(.borderedProminent)
                                .tint(.green)
                                .disabled(viewModel.selectedForUpgrade.isEmpty)
                            }
                            .padding(.trailing, 16)
                            .padding(.top, 10)
                        }
                    }

                    if viewModel.isLoadingOutdated {
                        ProgressView()
                            .controlSize(.small)
                            .padding(16)
                    } else {
                        Table(viewModel.outdatedPackages) {
                            TableColumn("") { pkg in
                                if pkg.isCask && !viewModel.hasAppPermission {
                                    Image(systemName: "lock.fill")
                                        .foregroundStyle(.secondary)
                                        .font(.caption2)
                                        .help(L10n.caskDisabled)
                                } else {
                                    CheckboxField(
                                        isChecked: viewModel.selectedForUpgrade.contains(pkg.name),
                                        action: { viewModel.toggleSelection(pkg.name) }
                                    )
                                }
                            }
                            .width(24)

                            TableColumn(L10n.packages) { pkg in
                                HStack(spacing: 4) {
                                    Image(systemName: pkg.isCask ? "app.dashed" : "terminal")
                                        .foregroundStyle(pkg.isCask ? .purple : .blue)
                                        .font(.caption)
                                    Text(pkg.name)
                                        .foregroundStyle(pkg.isCask && !viewModel.hasAppPermission ? .secondary : .primary)
                                    if pkg.pinned {
                                        Image(systemName: "pin.fill")
                                            .foregroundStyle(.secondary)
                                            .font(.caption2)
                                            .help(L10n.pinned)
                                    }
                                    if pkg.isCask && !viewModel.hasAppPermission {
                                        Image(systemName: "lock.fill")
                                            .foregroundStyle(.secondary)
                                            .font(.caption2)
                                    }
                                }
                            }
                            .width(min: 120)

                            TableColumn(L10n.type) { pkg in
                                Text(pkg.isCask ? L10n.cask : L10n.formula)
                                    .font(.caption)
                            }
                            .width(60)

                            TableColumn(L10n.version) { pkg in
                                Text(pkg.displayVersion)
                                    .font(.system(.caption, design: .monospaced))
                            }
                        }
                        .tableStyle(.bordered)
                        .frame(maxHeight: 150)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 8)
                    }
                }
            }
        }
    }

    private var outputSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text(L10n.output)
                    .font(.headline)
                    .padding(.horizontal, 16)
                    .padding(.top, 10)

                Spacer()

                Toggle(L10n.verboseOutput, isOn: $viewModel.verboseOutput)
                    .toggleStyle(.checkbox)
                    .font(.caption)
                    .padding(.trailing, 16)
                    .padding(.top, 10)

                if viewModel.runningOp != nil {
                    Button(action: { viewModel.cancel() }) {
                        Label(L10n.cancel, systemImage: "xmark.circle")
                            .controlSize(.small)
                    }
                    .buttonStyle(.bordered)
                    .padding(.trailing, 16)
                    .padding(.top, 10)
                }

                if !viewModel.outputText.isEmpty {
                    Button(action: { viewModel.clearOutput() }) {
                        Image(systemName: "trash")
                            .controlSize(.small)
                    }
                    .buttonStyle(.borderless)
                    .padding(.trailing, 16)
                    .padding(.top, 10)
                }
            }

            if viewModel.runningOp != nil {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(viewModel.runningOp!.displayName + "...")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 6)
            }

            ScrollViewReader { proxy in
                ScrollView {
                    Text(viewModel.outputText)
                        .font(.system(.body, design: .monospaced))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(16)
                        .id("output")
                }
                .background(Color(nsColor: .textBackgroundColor))
                .onChange(of: viewModel.outputText) { _, _ in
                    proxy.scrollTo("output", anchor: .bottom)
                }
            }
        }
        .frame(maxHeight: .infinity)
    }
}

struct OperationCard: View {
    let operation: BrewOperation
    let isRunning: Bool
    let isDisabled: Bool
    let onExecute: () -> Void
    var extra: AnyView = AnyView(EmptyView())

    init(operation: BrewOperation, isRunning: Bool, isDisabled: Bool, onExecute: @escaping () -> Void) {
        self.operation = operation
        self.isRunning = isRunning
        self.isDisabled = isDisabled
        self.onExecute = onExecute
    }

    init<Extra: View>(operation: BrewOperation, isRunning: Bool, isDisabled: Bool, onExecute: @escaping () -> Void, @ViewBuilder extra: () -> Extra) {
        self.operation = operation
        self.isRunning = isRunning
        self.isDisabled = isDisabled
        self.onExecute = onExecute
        self.extra = AnyView(extra())
    }

    var body: some View {
        VStack(spacing: 12) {
            Image(systemName: operation.icon)
                .font(.system(size: 28))
                .foregroundStyle(operation.color)
                .frame(height: 32)

            Text(operation.displayName)
                .font(.headline)

            Text(operation.subtitle)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .lineLimit(2)
                .fixedSize(horizontal: false, vertical: true)

            extra

            Spacer()

            if isRunning {
                ProgressView()
                    .controlSize(.small)
            } else {
                Button(action: onExecute) {
                    Text(L10n.execute)
                }
                .buttonStyle(.borderedProminent)
                .tint(operation.color)
                .disabled(isDisabled)
            }
        }
        .padding(20)
        .frame(maxWidth: .infinity, minHeight: 150)
        .background(.background.secondary)
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isRunning ? operation.color.opacity(0.5) : Color.clear, lineWidth: 2)
        )
    }
}

struct CheckboxField: View {
    let isChecked: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(systemName: isChecked ? "checkmark.square" : "square")
                .foregroundStyle(isChecked ? .green : .secondary)
        }
        .buttonStyle(.plain)
    }
}
