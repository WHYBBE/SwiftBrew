import SwiftUI

struct TapsView: View {
    @StateObject private var viewModel: TapsViewModel

    init(proxySettings: ProxySettings) {
        _viewModel = StateObject(wrappedValue: TapsViewModel(proxySettings: proxySettings))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TextField(L10n.tapPlaceholder, text: $viewModel.newTapName)
                    .textFieldStyle(.roundedBorder)
                    .onSubmit { viewModel.addTap() }

                Button(L10n.addTap) { viewModel.addTap() }
                    .buttonStyle(.borderedProminent)
                    .disabled(viewModel.newTapName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || viewModel.isOperating)

                Button {
                    Task { await viewModel.load() }
                } label: {
                    Label(L10n.refresh, systemImage: "arrow.clockwise")
                }
                .disabled(viewModel.isLoading || viewModel.isOperating)
            }
            .padding()

            HStack {
                TextField(L10n.searchTaps, text: $viewModel.searchText)
                    .textFieldStyle(.roundedBorder)
            }
            .padding(.horizontal)
            .padding(.bottom, 8)

            Divider()

            if viewModel.isLoading && viewModel.taps.isEmpty {
                ProgressView(L10n.loadingTaps)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.filtered.isEmpty {
                ContentUnavailableView(L10n.noTaps, systemImage: "shippingbox", description: Text(L10n.noTapsDesc))
            } else {
                Table(viewModel.filtered) {
                    TableColumn(L10n.tap) { tap in
                        HStack(spacing: 6) {
                            Text(tap.name)
                                .fontWeight(.medium)
                            if tap.official {
                                Text(L10n.official)
                                    .font(.caption2)
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 1)
                                    .background(Color.blue.opacity(0.12))
                                    .cornerRadius(3)
                            }
                        }
                    }
                    .width(min: 180)

                    TableColumn(L10n.formulae) { tap in
                        Text("\(tap.formulaCount)")
                            .font(.caption.monospaced())
                    }
                    .width(70)

                    TableColumn(L10n.casks) { tap in
                        Text("\(tap.caskCount)")
                            .font(.caption.monospaced())
                    }
                    .width(70)

                    TableColumn(L10n.remote) { tap in
                        Text(tap.remote ?? "-")
                            .font(.caption)
                            .lineLimit(1)
                            .foregroundStyle(.secondary)
                    }

                    TableColumn(L10n.actions) { tap in
                        Button(role: .destructive) {
                            viewModel.removeTap(tap)
                        } label: {
                            Text(L10n.untap)
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)
                        .disabled(
                            viewModel.isOperating
                            || tap.name == "homebrew/core"
                            || tap.name == "homebrew/cask"
                        )
                    }
                    .width(90)
                }
            }
        }
        .task { await viewModel.load() }
        .alert(L10n.error, isPresented: .constant(viewModel.errorMessage != nil), actions: {
            Button(L10n.ok) { viewModel.errorMessage = nil }
        }, message: {
            Text(viewModel.errorMessage ?? "")
        })
        .sheet(isPresented: $viewModel.showOutput) {
            OutputSheet(output: viewModel.operationOutput ?? "", isPresented: $viewModel.showOutput)
        }
    }
}
