// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Vega",
    platforms: [.macOS(.v13)],
    targets: [
        // Profile discovery and launch arguments: no UI, so it can be unit tested.
        .target(name: "VegaCore", path: "Sources/VegaCore"),
        .executableTarget(name: "Vega", dependencies: ["VegaCore"], path: "Sources/Vega"),
        .testTarget(name: "VegaCoreTests", dependencies: ["VegaCore"], path: "Tests/VegaCoreTests"),
    ]
)
