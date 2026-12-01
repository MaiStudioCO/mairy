// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Mairy",
    platforms: [.macOS(.v14)],
    dependencies: [
        // On-device Whisper speech recognition (Core ML / Neural Engine), for Turkish voice-to-text.
        .package(url: "https://github.com/argmaxinc/WhisperKit.git", from: "1.1.1"),
    ],
    targets: [
        .executableTarget(
            name: "Mairy",
            dependencies: [.product(name: "WhisperKit", package: "WhisperKit")],
            path: "Sources/Mairy",
            linkerSettings: [.linkedFramework("LocalAuthentication")]
        ),
        .testTarget(name: "MairyTests", dependencies: ["Mairy"], path: "Tests/MairyTests"),
    ]
)
