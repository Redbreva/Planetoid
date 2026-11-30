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
    targets: [
        .target(
            name: "PlanetoidCore",
            path: "Sources/PlanetoidCore"
        ),
        .executableTarget(
            name: "PlanetoidApp",
            dependencies: ["PlanetoidCore"],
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
