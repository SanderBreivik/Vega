// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "Vega",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(name: "Vega", path: "Sources/Vega")
    ]
)
