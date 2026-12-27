// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "AbfallCore",
    platforms: [.iOS(.v17), .macOS(.v13)],
    products: [.library(name: "AbfallCore", targets: ["AbfallCore"])],
    targets: [
        .target(name: "AbfallCore", path: "Abfallkalender/Core"),
        .testTarget(name: "AbfallCoreTests", dependencies: ["AbfallCore"], path: "AbfallCoreTests")
    ]
)
