// swift-tools-version: 6.1
import PackageDescription
let package = Package(
    name: "Lyridoodle",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "Lyridoodle"),
        .testTarget(name: "LyridoodleTests", dependencies: ["Lyridoodle"])
    ]
)
