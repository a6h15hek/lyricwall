// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "LyricWall",
    platforms: [.macOS(.v13)],
    targets: [
        .executableTarget(
            name: "LyricWall",
            path: "Sources/LyricWall"
        )
    ]
)
