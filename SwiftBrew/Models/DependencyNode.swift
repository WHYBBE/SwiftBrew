import Foundation

struct DependencyNode: Identifiable {
    let id = UUID()
    let name: String
    let isCask: Bool
    let version: String?
    let children: [DependencyNode]
    let systemDependencies: [String]

    var hasChildren: Bool { !children.isEmpty || !systemDependencies.isEmpty }
}
