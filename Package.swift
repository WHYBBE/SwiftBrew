// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "SwiftBrew",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "SwiftBrew", targets: ["SwiftBrew"])
    ],
    targets: [
        .executableTarget(
            name: "SwiftBrew",
            path: "SwiftBrew",
            exclude: [
                "SwiftBrew.entitlements"
            ],
            resources: [
                .process("Assets.xcassets")
            ]
        )
    ]
)
