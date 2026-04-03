// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "VibeAtoll",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "VibeAtoll",
            path: "Sources/VibeAtoll"
        )
    ]
)
