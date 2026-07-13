import SwiftUI

struct BundleView: View {
    @StateObject private var viewModel: BundleViewModel

    init(proxySettings: ProxySettings) {
        _viewModel = StateObject(wrappedValue: BundleViewModel(proxySettings: proxySettings))
    }

    var body: some View {
        VStack(spacing: 24) {
            VStack(spacing: 8) {
                Image(systemName: "doc.text")
                    .font(.system(size: 40))
                    .foregroundStyle(.blue)
                Text(L10n.bundle)
                    .font(.title2.weight(.semibold))
                Text(L10n.bundleDesc)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: 480)
            }
            .padding(.top, 40)

            HStack(spacing: 16) {
                Button {
                    viewModel.dumpBrewfile()
                } label: {
                    Label(L10n.bundleDump, systemImage: "square.and.arrow.up")
                        .frame(minWidth: 160)
                }
                .buttonStyle(.borderedProminent)
                .disabled(viewModel.isOperating)

                Button {
                    viewModel.installBrewfile()
                } label: {
                    Label(L10n.bundleInstall, systemImage: "square.and.arrow.down")
                        .frame(minWidth: 160)
                }
                .buttonStyle(.bordered)
                .disabled(viewModel.isOperating)
            }

            if viewModel.isOperating {
                ProgressView(L10n.running)
                    .controlSize(.small)
            }

            if let path = viewModel.lastFilePath {
                Text(path)
                    .font(.caption.monospaced())
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }

            Spacer()
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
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
