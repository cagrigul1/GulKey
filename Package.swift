// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "GulKeyCore",
    products: [],
    targets: [
        .target(
            name: "GulKeyCore",
            path: "Shared/Core"
        ),
        .testTarget(
            name: "GulKeyCoreTests",
            dependencies: ["GulKeyCore"],
            path: "Tests"
        )
    ]
)
