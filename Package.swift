// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "Chinni",
    platforms: [.macOS(.v15)],
    products: [.library(name: "ChinniCore", targets: ["ChinniCore"])],
    dependencies: [.package(url: "https://github.com/sparkle-project/Sparkle", from: "2.11.1")],
    targets: [
        .target(name: "ChinniCore", linkerSettings: [.linkedLibrary("AppleArchive")]),
        .executableTarget(
            name: "Chinni",
            dependencies: ["ChinniCore", .product(name: "Sparkle", package: "Sparkle")],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks",
                                          // The menu bar app sits in Contents/Library/LoginItems and shares the framework.
                                          "-Xlinker", "-rpath", "-Xlinker", "@executable_path/../../../../../Frameworks"])]),
        .executableTarget(name: "izchi", dependencies: ["ChinniCore"]),
        .testTarget(name: "ChinniCoreTests", dependencies: ["ChinniCore"]),
    ],
    swiftLanguageModes: [.v6]
)
