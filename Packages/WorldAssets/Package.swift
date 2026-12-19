// swift-tools-version: 6.2
// Owner: technical-architect (this manifest). Resources/**: art-audio (licence for every file in manifest.json
// and docs/CREDITS.md). Resource file names must be unique: `.process` flattens folders.
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "WorldAssets",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [.library(name: "WorldAssets", targets: ["WorldAssets"])],
    targets: [
        .target(name: "WorldAssets", resources: [.process("Resources")], swiftSettings: strict),
        .testTarget(name: "WorldAssetsTests", dependencies: ["WorldAssets"], swiftSettings: strict),
    ]
)
