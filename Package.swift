// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "wakebook",
    platforms: [.macOS(.v14)],
    targets: [
        .target(name: "WakebookCore"),
        .executableTarget(name: "wakebook", dependencies: ["WakebookCore"]),
        .executableTarget(name: "WakebookApp", dependencies: ["WakebookCore"]),
        .testTarget(name: "WakebookCoreTests", dependencies: ["WakebookCore"]),
    ]
)
