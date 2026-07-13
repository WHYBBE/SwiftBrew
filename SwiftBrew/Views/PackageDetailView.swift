import SwiftUI

struct PackageDetailView<Actions: PackageActions>: View {
    let package: BrewPackage
    @ObservedObject var viewModel: Actions
    var isLoading: Bool = false
    /// When false, show install for packages not yet on the system (search results).
    var showInstallIfMissing: Bool = false

    @State private var reverseDeps: [String] = []
    @State private var loadingUses = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerSection
                statusSection
                infoSection
                depsSection
                usesSection
                actionSection
            }
            .padding(24)
        }
        .task(id: package.id) {
            loadingUses = true
            reverseDeps = await viewModel.loadUses(for: package)
            loadingUses = false
        }
    }

    private var headerSection: some View {
        HStack(alignment: .top) {
            Image(systemName: package.isCask ? "app.dashed" : "terminal")
                .font(.system(size: 40))
                .foregroundStyle(package.isCask ? .purple : .blue)
                .frame(width: 50)

            VStack(alignment: .leading, spacing: 6) {
                Text(package.name)
                    .font(.title2)
                    .fontWeight(.bold)

                if !package.aliases.isEmpty {
                    Text(package.aliases.joined(separator: ", "))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                HStack(spacing: 8) {
                    Text(package.isCask ? L10n.cask : L10n.formula)
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(package.isCask ? Color.purple.opacity(0.15) : Color.blue.opacity(0.15))
                        .cornerRadius(4)

                    if package.isInstalled {
                        Text(L10n.installed)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.15))
                            .cornerRadius(4)
                    }

                    if package.isOutdated {
                        Text(L10n.canUpgrade)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.15))
                            .foregroundStyle(.orange)
                            .cornerRadius(4)
                    }

                    if package.kegOnly {
                        Text(L10n.kegOnly)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.yellow.opacity(0.15))
                            .foregroundStyle(.yellow)
                            .cornerRadius(4)
                    }

                    if package.isPinned {
                        Text(L10n.pinned)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.gray.opacity(0.15))
                            .foregroundStyle(.secondary)
                            .cornerRadius(4)
                    }
                }
            }

            Spacer()

            if isLoading {
                ProgressView()
                    .controlSize(.regular)
            }
        }
    }

    private var statusSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 24) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.localVersion)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        if package.isInstalled, let installed = package.installedVersion {
                            Text(installed)
                                .font(.body.monospaced())
                                .fontWeight(.medium)
                        } else {
                            Text(L10n.notInstalled)
                                .font(.body)
                                .fontWeight(.medium)
                                .foregroundStyle(.secondary)
                        }
                    }

                    Image(systemName: "arrow.right")
                        .foregroundStyle(.tertiary)

                    VStack(alignment: .leading, spacing: 2) {
                        Text(L10n.repoVersion)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                        Text(package.latestVersion ?? "-")
                            .font(.body.monospaced())
                            .fontWeight(.medium)
                            .foregroundStyle(package.isOutdated ? .orange : .primary)
                    }

                    Spacer(minLength: 0)

                    if package.isInstalled {
                        if package.isOutdated {
                            Label(L10n.canUpgrade, systemImage: "arrow.up.circle.fill")
                                .font(.callout.weight(.medium))
                                .foregroundStyle(.orange)
                        } else {
                            Label(L10n.upToDate, systemImage: "checkmark.circle.fill")
                                .font(.callout.weight(.medium))
                                .foregroundStyle(.green)
                        }
                    } else {
                        Label(L10n.notInstalled, systemImage: "circle.dashed")
                            .font(.callout.weight(.medium))
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(L10n.status)
                .font(.headline)
        }
    }

    private var infoSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                if let desc = package.desc {
                    LabeledContent(L10n.description, value: desc)
                } else if isLoading {
                    LabeledContent(L10n.description) {
                        Text("...")
                            .foregroundStyle(.secondary)
                    }
                }

                if let homepage = package.homepage, let url = URL(string: homepage) {
                    LabeledContent(L10n.homepage) {
                        Link(homepage, destination: url)
                    }
                }

                if package.isInstalled, let local = package.installedVersion {
                    LabeledContent(L10n.localVersion, value: local)
                }
                if let latest = package.latestVersion {
                    LabeledContent(L10n.repoVersion, value: latest)
                }
                LabeledContent(L10n.fullName, value: package.fullName)

                if let tap = package.tap {
                    LabeledContent(L10n.tap, value: tap)
                }

                if let license = package.license {
                    LabeledContent(L10n.pkgLicense, value: license)
                }

                if package.kegOnly {
                    LabeledContent(L10n.kegOnly) {
                        Text(L10n.kegOnlyDesc)
                            .foregroundStyle(.secondary)
                    }
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(L10n.packageInfo)
                .font(.headline)
        }
    }

    private var depsSection: some View {
        Group {
            if !package.dependencies.isEmpty || !package.buildDependencies.isEmpty {
                GroupBox {
                    VStack(alignment: .leading, spacing: 12) {
                        if !package.dependencies.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L10n.deps)
                                    .font(.subheadline.weight(.semibold))
                                FlowLayout(spacing: 6) {
                                    ForEach(package.dependencies, id: \.self) { dep in
                                        Text(dep)
                                            .font(.callout.monospaced())
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color.blue.opacity(0.08))
                                            .cornerRadius(5)
                                    }
                                }
                            }
                        }

                        if !package.buildDependencies.isEmpty {
                            VStack(alignment: .leading, spacing: 6) {
                                Text(L10n.buildDeps)
                                    .font(.subheadline.weight(.semibold))
                                FlowLayout(spacing: 6) {
                                    ForEach(package.buildDependencies, id: \.self) { dep in
                                        Text(dep)
                                            .font(.callout.monospaced())
                                            .padding(.horizontal, 8)
                                            .padding(.vertical, 3)
                                            .background(Color.purple.opacity(0.08))
                                            .cornerRadius(5)
                                    }
                                }
                            }
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                } label: {
                    Text(L10n.dependencies)
                        .font(.headline)
                }
            }
        }
    }

    private var usesSection: some View {
        Group {
            if package.isInstalled && !package.isCask {
                GroupBox {
                    if loadingUses {
                        ProgressView()
                            .controlSize(.small)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if reverseDeps.isEmpty {
                        Text(L10n.noReverseDeps)
                            .foregroundStyle(.secondary)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else {
                        FlowLayout(spacing: 6) {
                            ForEach(reverseDeps, id: \.self) { dep in
                                Text(dep)
                                    .font(.callout.monospaced())
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.orange.opacity(0.1))
                                    .cornerRadius(5)
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }
                } label: {
                    Text(L10n.usedBy)
                        .font(.headline)
                }
            }
        }
    }

    private var actionSection: some View {
        GroupBox {
            HStack(spacing: 12) {
                if !package.isInstalled && showInstallIfMissing {
                    Button(action: { viewModel.install(package.name, isCask: package.isCask) }) {
                        Label(L10n.install, systemImage: "plus.circle")
                    }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.isOperating)
                }

                if package.isInstalled {
                    Button(action: { viewModel.reinstall(package) }) {
                        Label(L10n.reinstall, systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(.bordered)
                    .disabled(viewModel.isOperating)

                    if !package.isCask {
                        if package.isPinned {
                            Button(action: { viewModel.unpin(package) }) {
                                Label(L10n.unpin, systemImage: "pin.slash")
                            }
                            .buttonStyle(.bordered)
                            .disabled(viewModel.isOperating)
                        } else {
                            Button(action: { viewModel.pin(package) }) {
                                Label(L10n.pin, systemImage: "pin")
                            }
                            .buttonStyle(.bordered)
                            .disabled(viewModel.isOperating)
                        }
                    }

                    Button(role: .destructive, action: { viewModel.requestUninstall(package, zap: false) }) {
                        Label(L10n.uninstall, systemImage: "trash")
                    }
                    .buttonStyle(.bordered)
                    .disabled(viewModel.isOperating)
                }

                if package.isOutdated {
                    Button(action: { viewModel.upgrade(package, greedy: package.isCask) }) {
                        Label(
                            package.isCask ? L10n.upgradeGreedy : L10n.upgrade,
                            systemImage: "arrow.up.circle"
                        )
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.orange)
                    .disabled(viewModel.isOperating || package.isPinned)
                }

                if package.isInstalled && !package.isCask && package.kegOnly {
                    Button(action: { viewModel.link(package, force: true) }) {
                        Label(L10n.link, systemImage: "link")
                    }
                    .buttonStyle(.bordered)
                    .disabled(viewModel.isOperating)

                    Button(action: { viewModel.unlink(package) }) {
                        Label(L10n.unlink, systemImage: "link.badge.plus")
                    }
                    .buttonStyle(.bordered)
                    .disabled(viewModel.isOperating)
                }

                if package.isInstalled && package.isCask {
                    Button(role: .destructive, action: { viewModel.requestUninstall(package, zap: true) }) {
                        Label(L10n.uninstallZap, systemImage: "trash.slash")
                    }
                    .buttonStyle(.bordered)
                    .disabled(viewModel.isOperating)
                }
            }
        } label: {
            Text(L10n.actions)
                .font(.headline)
        }
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let result = arrange(proposal: proposal, subviews: subviews)
        return result.size
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let result = arrange(proposal: proposal, subviews: subviews)
        for (index, position) in result.positions.enumerated() {
            subviews[index].place(at: CGPoint(x: bounds.minX + position.x, y: bounds.minY + position.y), proposal: .unspecified)
        }
    }

    private func arrange(proposal: ProposedViewSize, subviews: Subviews) -> (positions: [CGPoint], size: CGSize) {
        let maxWidth = proposal.width ?? .infinity
        var positions: [CGPoint] = []
        var x: CGFloat = 0
        var y: CGFloat = 0
        var rowHeight: CGFloat = 0
        var maxX: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > maxWidth, x > 0 {
                x = 0
                y += rowHeight + spacing
                rowHeight = 0
            }
            positions.append(CGPoint(x: x, y: y))
            rowHeight = max(rowHeight, size.height)
            x += size.width + spacing
            maxX = max(maxX, x)
        }

        return (positions, CGSize(width: maxX, height: y + rowHeight))
    }
}
