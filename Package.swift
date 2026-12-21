// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Planetoid",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "PlanetoidCore", targets: ["PlanetoidCore"]),
        .executable(name: "PlanetoidApp", targets: ["PlanetoidApp"])
    ],
    dependencies: [
        .package(url: "https://github.com/Redbreva/BBCGameKit.git", from: "1.1.1")
    ],
    targets: [
        .target(
            name: "PlanetoidCore",
            dependencies: [.product(name: "BBCHighScores", package: "BBCGameKit")],
            path: "Sources/PlanetoidCore"
        ),
        .executableTarget(
            name: "PlanetoidApp",
            dependencies: [
                "PlanetoidCore",
                .product(name: "BBCController", package: "BBCGameKit"),
                .product(name: "BBCFrame", package: "BBCGameKit"),
                .product(name: "BBCAppShell", package: "BBCGameKit")
            ],
            path: "Sources/PlanetoidApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("Metal"),
                .linkedFramework("MetalKit"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("GameController"),
                .linkedFramework("CoreHaptics")
            ]
        ),
        .testTarget(
            name: "PlanetoidCoreTests",
            dependencies: ["PlanetoidCore"],
            path: "Tests/PlanetoidCoreTests"
        )
    ]
)
