// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "AuthTrustIndicator",
    platforms: [
        .macOS(.v12)
    ],
    products: [
        .library(
            name: "AuthTrustCore",
            targets: ["AuthTrustCore"]
        ),
        .executable(
            name: "AuthTrustIndicator",
            targets: ["AuthTrustIndicator"]
        )
    ],
    targets: [
        .target(
            name: "AuthTrustCore"
        ),
        .executableTarget(
            name: "AuthTrustIndicator",
            dependencies: ["AuthTrustCore"]
        ),
        .testTarget(
            name: "AuthTrustCoreTests",
            dependencies: ["AuthTrustCore"]
        )
    ]
)
