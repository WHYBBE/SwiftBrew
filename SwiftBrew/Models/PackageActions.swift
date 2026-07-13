import Foundation

/// Shared package operations for list and search detail panes.
@MainActor
protocol PackageActions: AnyObject, ObservableObject {
    var isOperating: Bool { get }
    func install(_ name: String, isCask: Bool)
    func requestUninstall(_ pkg: BrewPackage, zap: Bool)
    func upgrade(_ pkg: BrewPackage, greedy: Bool)
    func reinstall(_ pkg: BrewPackage)
    func pin(_ pkg: BrewPackage)
    func unpin(_ pkg: BrewPackage)
    func link(_ pkg: BrewPackage, force: Bool)
    func unlink(_ pkg: BrewPackage)
    func loadUses(for pkg: BrewPackage) async -> [String]
}

extension PackageActions {
    func requestUninstall(_ pkg: BrewPackage) {
        requestUninstall(pkg, zap: false)
    }

    func upgrade(_ pkg: BrewPackage) {
        upgrade(pkg, greedy: pkg.isCask)
    }

    func link(_ pkg: BrewPackage) {
        link(pkg, force: true)
    }
}
