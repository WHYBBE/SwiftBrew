import Foundation

struct DependencyNode: Identifiable {
    /// Unique per tree path so the same package under different parents stays distinct.
    let id: String
    let name: String
    let isCask: Bool
    let version: String?
    let children: [DependencyNode]
    let systemDependencies: [String]

    var hasChildren: Bool { !children.isEmpty || !systemDependencies.isEmpty }

    init(
        id: String? = nil,
        name: String,
        isCask: Bool,
        version: String?,
        children: [DependencyNode],
        systemDependencies: [String]
    ) {
        self.id = id ?? "\(isCask ? "cask" : "formula"):\(name)"
        self.name = name
        self.isCask = isCask
        self.version = version
        self.children = children
        self.systemDependencies = systemDependencies
    }
}
