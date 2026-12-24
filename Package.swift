// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Chinni",
    platforms: [.macOS(.v15)],
    products: [.library(name: "ChinniCore", targets: ["ChinniCore"])],
    targets: [
        .target(name: "ChinniCore"),
        .executableTarget(name: "Chinni", dependencies: ["ChinniCore"]),
        .testTarget(name: "ChinniCoreTests", dependencies: ["ChinniCore"]),
    ],
    swiftLanguageModes: [.v6]
)
