// swift-tools-version: 6.2
// Owner: technical-architect (this manifest). Sources: platform-ui-engineer; Sources/GameServices/Contracts: architect.
// No third-party dependencies. An ad network, if ever approved (docs/SECURITY.md R-01), goes in its own
// package (Packages/AdsAdapter) that implements AdProvider, never in here.
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "GameServices",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [.library(name: "GameServices", targets: ["GameServices"])],
    // WorldAssets supplies the bundled sound files the feel/audio services play (no code dependency back).
    dependencies: [.package(path: "../GameCore"), .package(path: "../WorldAssets")],
    targets: [
        .target(
            name: "GameServices",
            dependencies: [
                .product(name: "GameCore", package: "GameCore"),
                .product(name: "WorldAssets", package: "WorldAssets"),
            ],
            swiftSettings: strict
        ),
        .testTarget(name: "GameServicesTests", dependencies: ["GameServices"], swiftSettings: strict),
    ]
)
