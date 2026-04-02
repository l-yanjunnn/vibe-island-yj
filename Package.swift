// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "VibeIslandYJ",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "VibeIslandYJ",
            path: "Sources/VibeIslandYJ"
        )
    ]
)
