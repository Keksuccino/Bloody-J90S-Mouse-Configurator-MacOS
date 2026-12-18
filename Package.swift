// swift-tools-version:6.0
import PackageDescription

let package = Package(
    name: "MouseConfigurator",
    defaultLocalization: "en",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "MouseKit", targets: ["MouseKit"]),
        .executable(name: "mousectl", targets: ["mousectl"]),
    ],
    targets: [
        .target(name: "MouseKit", linkerSettings: [.linkedFramework("IOKit")]),
        .executableTarget(name: "mousectl", dependencies: ["MouseKit"]),
        .testTarget(name: "MouseKitTests", dependencies: ["MouseKit"]),
    ]
)
