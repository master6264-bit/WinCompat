// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "WinCompat",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "Core",
            targets: ["Core"]
        ),
        .executable(
            name: "WinCompatRunner",
            targets: ["WinCompatRunner"]
        ),
        .executable(
            name: "WinCompatApp",
            targets: ["WinCompatApp"]
        )
    ],
    targets: [
        .target(
            name: "Core",
            path: "Sources/Core"
        ),
        .executableTarget(
            name: "WinCompatRunner",
            dependencies: ["Core"],
            path: "Sources/WinCompatRunner"
        ),
        .executableTarget(
            name: "WinCompatApp",
            dependencies: ["Core"],
            path: "Sources/WinCompatApp"
        ),
        .testTarget(
            name: "CoreTests",
            dependencies: ["Core"],
            path: "Tests/CoreTests"
        ),
        .testTarget(
            name: "RuntimeIntegrationTests",
            dependencies: ["Core"],
            path: "Tests/RuntimeIntegrationTests"
        )
    ]
)
