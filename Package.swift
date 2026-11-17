// swift-tools-version: 6.0
import PackageDescription
let package = Package(
    name: "PocketOrchardCore",
    platforms: [.macOS(.v13)],
    products: [.library(name: "PocketOrchardCore", targets: ["PocketOrchardCore"])],
    targets: [
        .target(name: "PocketOrchardCore", path: "PocketOrchard/Core"),
        .target(name: "OrchardModel", dependencies: ["PocketOrchardCore"], path: "PocketOrchard/App"),
        .testTarget(name: "PocketOrchardCoreTests", dependencies: ["PocketOrchardCore"], path: "Tests/PocketOrchardCoreTests"),
        .testTarget(name: "OrchardModelTests", dependencies: ["OrchardModel", "PocketOrchardCore"], path: "Tests/OrchardModelTests")
    ]
)
