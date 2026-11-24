// swift-tools-version:6.2
import PackageDescription

let package = Package(
    name: "Chalkbox",
    platforms: [.macOS(.v14)],
    dependencies: [
        .package(url: "https://github.com/sindresorhus/KeyboardShortcuts", exact: "3.1.0"),
    ],
    targets: [
        .target(name: "ChalkboxCore"),
        .executableTarget(
            name: "Chalkbox",
            dependencies: ["ChalkboxCore", "KeyboardShortcuts"]
        ),
        .testTarget(name: "ChalkboxCoreTests", dependencies: ["ChalkboxCore"]),
    ]
)
