// swift-tools-version: 6.0
import PackageDescription
let package = Package(name: "PocketOrchardCore", products: [.library(name: "PocketOrchardCore", targets: ["PocketOrchardCore"])], targets: [.target(name: "PocketOrchardCore", path: "PocketOrchard/Core"), .testTarget(name: "PocketOrchardCoreTests", dependencies: ["PocketOrchardCore"], path: "Tests/PocketOrchardCoreTests")])
