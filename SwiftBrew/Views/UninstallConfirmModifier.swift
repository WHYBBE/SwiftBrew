import SwiftUI

/// Shared uninstall confirmation UI for package list and search.
struct UninstallConfirmModifier: ViewModifier {
    @Binding var isPresented: Bool
    let isLoadingDependents: Bool
    let pendingPackage: BrewPackage?
    let dependents: [String]
    let withZap: Bool
    let onConfirm: () -> Void
    let onCancel: () -> Void

    func body(content: Content) -> some View {
        content.confirmationDialog(
            L10n.confirmUninstallTitle,
            isPresented: $isPresented,
            titleVisibility: .visible
        ) {
            Button(withZap ? L10n.uninstallZap : L10n.uninstall, role: .destructive) {
                onConfirm()
            }
            Button(L10n.cancel, role: .cancel) {
                onCancel()
            }
        } message: {
            if isLoadingDependents {
                Text(L10n.checkingDependents)
            } else if let pkg = pendingPackage {
                if withZap {
                    Text(String(format: L10n.confirmZap, pkg.name))
                } else if dependents.isEmpty {
                    Text(String(format: L10n.confirmUninstallNoDeps, pkg.name))
                } else {
                    Text(String(format: L10n.confirmUninstallWithDeps, pkg.name, dependents.joined(separator: ", ")))
                }
            }
        }
    }
}

extension View {
    func uninstallConfirm(
        isPresented: Binding<Bool>,
        isLoadingDependents: Bool,
        pendingPackage: BrewPackage?,
        dependents: [String],
        withZap: Bool,
        onConfirm: @escaping () -> Void,
        onCancel: @escaping () -> Void
    ) -> some View {
        modifier(UninstallConfirmModifier(
            isPresented: isPresented,
            isLoadingDependents: isLoadingDependents,
            pendingPackage: pendingPackage,
            dependents: dependents,
            withZap: withZap,
            onConfirm: onConfirm,
            onCancel: onCancel
        ))
    }
}
