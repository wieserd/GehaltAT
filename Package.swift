// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GehaltAT",
    defaultLocalization: "de",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .executable(
            name: "GehaltATApp",
            targets: ["GehaltATApp"]
        )
    ],
    targets: [
        .executableTarget(
            name: "GehaltATApp",
            dependencies: []
        )
    ]
)
