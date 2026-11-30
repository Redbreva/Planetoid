// swift-tools-version: 5.10
import PackageDescription

let package = Package(
    name: "Skywarden",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "SkywardenCore", targets: ["SkywardenCore"]),
        .executable(name: "SkywardenApp", targets: ["SkywardenApp"])
    ],
    targets: [
        .target(
            name: "SkywardenCore",
            path: "Sources/SkywardenCore"
        ),
        .executableTarget(
            name: "SkywardenApp",
            dependencies: ["SkywardenCore"],
            path: "Sources/SkywardenApp",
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
            name: "SkywardenCoreTests",
            dependencies: ["SkywardenCore"],
            path: "Tests/SkywardenCoreTests"
        )
    ]
)
