// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "FuelPeek",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(
            name: "FuelPeek",
            targets: ["FuelPeek"]
        )
    ],
    targets: [
        .executableTarget(
            name: "FuelPeek",
            path: "Sources/FuelPeek",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("ServiceManagement")
            ]
        )
    ]
)
