import SwiftUI

struct PackageDetailView: View {
    let package: BrewPackage
    @ObservedObject var viewModel: PackageListViewModel

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                headerSection
                infoSection
                actionSection
            }
            .padding(24)
        }
    }

    private var headerSection: some View {
        HStack {
            Image(systemName: package.isCask ? "app.dashed" : "terminal")
                .font(.system(size: 36))
                .foregroundStyle(package.isCask ? .purple : .blue)

            VStack(alignment: .leading, spacing: 4) {
                Text(package.name)
                    .font(.title)
                    .fontWeight(.bold)
                HStack(spacing: 8) {
                    Text(package.isCask ? L10n.cask : L10n.formula)
                        .font(.caption)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(package.isCask ? Color.purple.opacity(0.15) : Color.blue.opacity(0.15))
                        .cornerRadius(4)

                    if package.isOutdated {
                        Text(L10n.outdatedTag)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.orange.opacity(0.15))
                            .cornerRadius(4)
                    }

                    if package.isInstalled {
                        Text(L10n.installed)
                            .font(.caption)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(Color.green.opacity(0.15))
                            .cornerRadius(4)
                    }
                }
            }

            Spacer()
        }
    }

    private var infoSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                if let desc = package.desc {
                    LabeledContent(L10n.description, value: desc)
                }
                if let homepage = package.homepage {
                    LabeledContent(L10n.homepage) {
                        Link(homepage, destination: URL(string: homepage)!)
                    }
                }
                LabeledContent(L10n.version, value: package.displayVersion)
                LabeledContent(L10n.fullName, value: package.fullName)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } label: {
            Text(L10n.packageInfo)
                .font(.headline)
        }
    }

    private var actionSection: some View {
        GroupBox {
            HStack(spacing: 12) {
                if package.isInstalled {
                    if package.isOutdated {
                        Button(action: { Task { await viewModel.upgrade(package) } }) {
                            Label(L10n.upgrade, systemImage: "arrow.up.circle")
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(viewModel.isOperating)
                    }

                    Button(role: .destructive, action: { Task { await viewModel.uninstall(package) } }) {
                        Label(L10n.uninstall, systemImage: "trash")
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
