// swift-tools-version: 6.2
// Owner: technical-architect (this manifest). Sources: platform-ui-engineer.
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "GameUI",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [.library(name: "GameUI", targets: ["GameUI"])],
    dependencies: [
        .package(path: "../GameCore"),
        .package(path: "../GameWorld"),
        .package(path: "../GameServices"),
    ],
    targets: [
        .target(
            name: "GameUI",
            dependencies: [
                .product(name: "GameCore", package: "GameCore"),
                .product(name: "GameWorld", package: "GameWorld"),
                .product(name: "GameServices", package: "GameServices"),
            ],
            swiftSettings: strict
        ),
        .testTarget(name: "GameUITests", dependencies: ["GameUI"], swiftSettings: strict),
    ]
)
