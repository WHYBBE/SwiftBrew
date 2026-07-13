import SwiftUI
import AppKit
import Combine

@MainActor
class BundleViewModel: ObservableObject {
    @Published var isOperating = false
    @Published var operationOutput: String?
    @Published var showOutput = false
    @Published var errorMessage: String?
    @Published var lastFilePath: String?

    let proxySettings: ProxySettings
    private let brewService = BrewService.shared
    private var opTask: Task<Void, Never>?

    init(proxySettings: ProxySettings) {
        self.proxySettings = proxySettings
    }

    func dumpBrewfile() {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = "Brewfile"
        panel.canCreateDirectories = true
        panel.allowedContentTypes = [.data]
        panel.message = L10n.bundleDumpMessage
        guard panel.runModal() == .OK, let url = panel.url else { return }
        lastFilePath = url.path
        runStream(brewService.bundleDumpStreaming(file: url.path, proxySettings: proxySettings))
    }

    func installBrewfile() {
        let panel = NSOpenPanel()
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.message = L10n.bundleInstallMessage
        guard panel.runModal() == .OK, let url = panel.url else { return }
        lastFilePath = url.path
        runStream(brewService.bundleInstallStreaming(file: url.path, proxySettings: proxySettings))
    }

    private func runStream(_ stream: BrewService.OutputStream) {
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
            } catch is CancellationError {
            } catch let error as BrewError {
                if case .cancelled = error {} else {
                    errorMessage = error.localizedDescription
                }
            } catch {
                errorMessage = error.localizedDescription
            }
            isOperating = false
        }
    }
}
