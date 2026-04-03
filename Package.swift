// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ClaudeIsland",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "ClaudeIslandApp", targets: ["ClaudeIslandApp"]),
    ],
    targets: [
        .executableTarget(
            name: "ClaudeIslandApp",
            dependencies: [],
            path: "Sources"
        ),
    ]
)
