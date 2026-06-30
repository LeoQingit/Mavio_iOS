// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "MavioBackendSmoke",
    platforms: [
        .macOS(.v13)
    ],
    dependencies: [
        .package(path: "../../Packages/MavioNetwork")
    ],
    targets: [
        .executableTarget(
            name: "MavioBackendSmoke",
            dependencies: [
                .product(name: "MavioNetwork", package: "MavioNetwork")
            ]
        ),
        .testTarget(
            name: "MavioBackendSmokeTests",
            dependencies: [
                "MavioBackendSmoke"
            ]
        )
    ]
)
