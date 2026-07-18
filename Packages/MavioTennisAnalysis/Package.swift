// swift-tools-version: 5.10

import PackageDescription

let package = Package(
    name: "MavioTennisAnalysis",
    platforms: [
        .iOS(.v17),
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MavioTennisCore",
            targets: ["MavioTennisCore"]
        ),
        .library(
            name: "MavioTennisAudio",
            targets: ["MavioTennisAudio"]
        ),
        .library(
            name: "MavioVideoClipper",
            targets: ["MavioVideoClipper"]
        )
    ],
    targets: [
        .target(
            name: "MavioTennisCore"
        ),
        .target(
            name: "MavioTennisAudio",
            dependencies: ["MavioTennisCore"],
            resources: [
                .process("Resources")
            ]
        ),
        .target(
            name: "MavioVideoClipper",
            dependencies: [
                "MavioTennisCore",
                "MavioTennisAudio"
            ]
        ),
        .testTarget(
            name: "MavioTennisCoreTests",
            dependencies: ["MavioTennisCore"]
        ),
        .testTarget(
            name: "MavioTennisAudioTests",
            dependencies: ["MavioTennisAudio"]
        ),
        .testTarget(
            name: "MavioVideoClipperTests",
            dependencies: ["MavioVideoClipper"]
        )
    ]
)
