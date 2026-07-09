// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "ScreenCaptureMCP",
    platforms: [.macOS(.v15)],
    dependencies: [
        .package(url: "https://github.com/modelcontextprotocol/swift-sdk.git", from: "0.11.0")
    ],
    targets: [
        .executableTarget(
            name: "ScreenCaptureMCP",
            dependencies: [
                .product(name: "MCP", package: "swift-sdk")
            ],
            path: "Sources/ScreenCaptureMCP",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .testTarget(
            name: "ScreenCaptureMCPTests",
            dependencies: ["ScreenCaptureMCP"],
            path: "Tests/ScreenCaptureMCPTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)
