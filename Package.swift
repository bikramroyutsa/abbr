// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "abbr",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "abbr", targets: ["abbr"]),
    ],
    targets: [
        .target(name: "abbrCore"),
        .executableTarget(name: "abbr", dependencies: ["abbrCore"]),
        .testTarget(name: "abbrCoreTests", dependencies: ["abbrCore"]),
    ]
)
