// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "KeyBeacon",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "KeyBeaconCore", targets: ["KeyBeaconCore"]),
        .executable(name: "KeyBeacon", targets: ["KeyBeaconApp"])
    ],
    targets: [
        .target(
            name: "KeyBeaconCore",
            path: "Sources/KeyBeaconCore"
        ),
        .executableTarget(
            name: "KeyBeaconApp",
            dependencies: ["KeyBeaconCore"],
            path: "Sources/KeyBeaconApp",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement")
            ]
        ),
        .testTarget(
            name: "KeyBeaconTests",
            dependencies: ["KeyBeaconCore"],
            path: "Tests/KeyBeaconTests"
        )
    ]
)
