// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "PIP-in",
    platforms: [.macOS(.v14)],
    products: [.executable(name: "PIP-in", targets: ["PIPin"])],
    targets: [
        .target(name: "PipCore"),
        .executableTarget(name: "PIPin", dependencies: ["PipCore"]),
        .testTarget(name: "PipCoreTests", dependencies: ["PipCore"])
    ]
)
