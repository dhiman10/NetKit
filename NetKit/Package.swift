// swift-tools-version: 6.3

// ┌─────────────────────────────────────────┐
// │  NetKit — Version History               │
// │                                         │
// │  0.1.0  2026-06-05  Initial release     │
// │                     Auth + Guest token  │
// │                     Retry + Backoff     │
// │                     Network Monitor     │
// └─────────────────────────────────────────┘

import PackageDescription

let package = Package(
    name: "NetKit",
    platforms: [
        .iOS(.v15),
        .macOS(.v13),
        .watchOS(.v9),
        .tvOS(.v16),
    ],
    products: [
        .library(
            name: "NetKit",
            targets: ["NetKit"]
        ),
    ],
    targets: [
        .target(
            name: "NetKit"
        ),
        .testTarget(
            name: "NetKitTests",
            dependencies: ["NetKit"]
        ),
    ],
    swiftLanguageModes: [.v6]
)
