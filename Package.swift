// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "StreamVibe",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "StreamVibeApp", targets: ["StreamVibeApp"]),
    ],
    targets: [
        .executableTarget(
            name: "StreamVibeApp",
            dependencies: [],
            path: "Sources"
        ),
    ]
)
