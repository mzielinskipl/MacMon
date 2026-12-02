// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "MacMon",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(name: "MacMon", path: "Sources/MacMon")
    ]
)
