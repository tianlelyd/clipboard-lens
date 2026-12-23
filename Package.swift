// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "ClipboardLens",
    platforms: [.macOS(.v14)],
    targets: [.executableTarget(name: "ClipboardLens", path: "Sources")]
)
