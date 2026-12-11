// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Spotlite",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "SpotliteCore", resources: [.process("Resources")]),
        .executableTarget(name: "Spotlite", dependencies: ["SpotliteCore"]),
        .testTarget(name: "SpotliteCoreTests", dependencies: ["SpotliteCore", "Spotlite"]),
    ]
)
