import SwiftUI

struct ServicesView: View {
    @StateObject private var viewModel: ServicesViewModel

    init(proxySettings: ProxySettings) {
        _viewModel = StateObject(wrappedValue: ServicesViewModel(proxySettings: proxySettings))
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                TextField(L10n.searchServices, text: $viewModel.searchText)
                    .textFieldStyle(.roundedBorder)
                Button {
                    Task { await viewModel.load() }
                } label: {
                    Label(L10n.refresh, systemImage: "arrow.clockwise")
                }
                .disabled(viewModel.isLoading || viewModel.isOperating)
            }
            .padding()

            Divider()

            if viewModel.isLoading && viewModel.services.isEmpty {
                ProgressView(L10n.loadingServices)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if viewModel.filtered.isEmpty {
                ContentUnavailableView(L10n.noServices, systemImage: "gearshape.2", description: Text(L10n.noServicesDesc))
            } else {
                Table(viewModel.filtered) {
                    TableColumn(L10n.packages) { item in
                        Text(item.name)
                            .fontWeight(.medium)
                    }
                    .width(min: 120)

                    TableColumn(L10n.status) { item in
                        HStack(spacing: 6) {
                            Circle()
                                .fill(item.running ? Color.green : Color.secondary.opacity(0.4))
                                .frame(width: 8, height: 8)
                            Text(item.statusDisplay)
                                .font(.caption.monospaced())
                            if let pid = item.pid {
                                Text("pid \(pid)")
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .width(140)

                    TableColumn(L10n.user) { item in
                        Text(item.user ?? "-")
                            .font(.caption)
                    }
                    .width(80)

                    TableColumn(L10n.actions) { item in
                        HStack(spacing: 6) {
                            Button(L10n.start) { viewModel.start(item) }
                                .disabled(viewModel.isOperating || item.running)
                            Button(L10n.stop) { viewModel.stop(item) }
                                .disabled(viewModel.isOperating || !item.running)
                            Button(L10n.restart) { viewModel.restart(item) }
                                .disabled(viewModel.isOperating)
                        }
                        .controlSize(.small)
                        .buttonStyle(.bordered)
                    }
                    .width(220)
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
