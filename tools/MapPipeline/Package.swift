// swift-tools-version: 6.2
// Owner: technical-architect (manifest and sanitiser contract); the map-data task implements the builder.
// Offline tool: OpenStreetMap (+ optional TfL layers) -> data/routes/<section>.route.json.
// Runs on the Mac only; nothing here ships in the app. Shares the route schema with the app by depending
// on GameCore's CoreContracts, so the tool and the game can never disagree on the format.
import PackageDescription

let strict: [SwiftSetting] = [.treatAllWarnings(as: .error)]

let package = Package(
    name: "MapPipeline",
    platforms: [.macOS("26.0")],
    products: [.executable(name: "map-pipeline", targets: ["map-pipeline"])],
    dependencies: [.package(path: "../../Packages/GameCore")],
    targets: [
        .target(
            name: "MapPipelineCore",
            dependencies: [.product(name: "GameCore", package: "GameCore")],
            swiftSettings: strict
        ),
        .executableTarget(name: "map-pipeline", dependencies: ["MapPipelineCore"], swiftSettings: strict),
        .testTarget(name: "MapPipelineCoreTests", dependencies: ["MapPipelineCore"], swiftSettings: strict),
    ]
)
