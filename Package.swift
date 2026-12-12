// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "QuickType",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "QuickType", targets: ["QuickType"]),
    ],
    targets: [
        .target(name: "QuickTypeCore"),
        .executableTarget(name: "QuickType", dependencies: ["QuickTypeCore"]),
        .testTarget(name: "QuickTypeCoreTests", dependencies: ["QuickTypeCore"]),
    ]
)
