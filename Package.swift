// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GehaltAT",
    defaultLocalization: "de",
    platforms: [
        .macOS(.v15),
        .iOS(.v18)
    ],
    products: [
        .library(
            name: "GehaltATCore",
            targets: ["GehaltATCore"]
        ),
        .library(
            name: "GehaltATUI",
            targets: ["GehaltATUI"]
        ),
        .executable(
            name: "GehaltATApp",
            targets: ["GehaltATApp"]
        ),
        .executable(
            name: "gehalt-at",
            targets: ["GehaltATCLI"]
        )
    ],
    targets: [
        .target(
            name: "GehaltATCore",
            dependencies: []
        ),
        .target(
            name: "GehaltATUI",
            dependencies: ["GehaltATCore"]
        ),
        .executableTarget(
            name: "GehaltATApp",
            dependencies: ["GehaltATUI", "GehaltATCore"]
        ),
        .executableTarget(
            name: "GehaltATCLI",
            dependencies: ["GehaltATCore", "GehaltATUI"]
        ),
        .testTarget(
            name: "GehaltATCoreTests",
            dependencies: ["GehaltATCore"]
        )
    ]
)
