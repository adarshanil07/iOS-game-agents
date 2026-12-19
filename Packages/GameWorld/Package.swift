// swift-tools-version: 6.2
// Owner: technical-architect (this manifest). Sources: gameplay-engineer; Sources/GameWorld/Contracts: architect.
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "GameWorld",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [.library(name: "GameWorld", targets: ["GameWorld"])],
    dependencies: [.package(path: "../GameCore"), .package(path: "../WorldAssets")],
    targets: [
        .target(
            name: "GameWorld",
            dependencies: [
                .product(name: "GameCore", package: "GameCore"),
                .product(name: "WorldAssets", package: "WorldAssets"),
            ],
            swiftSettings: strict
        ),
        .testTarget(name: "GameWorldTests", dependencies: ["GameWorld"], swiftSettings: strict),
    ]
)
