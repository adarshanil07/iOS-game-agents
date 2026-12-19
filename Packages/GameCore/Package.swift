// swift-tools-version: 6.2
// Owner: technical-architect (this manifest). Targets' sources: see docs/ARCHITECTURE.md ownership map.
import PackageDescription

/// Every target: Swift 6 language mode (tools 6.2 default), complete strict concurrency (implied by Swift 6),
/// warnings are errors.
let strict: [SwiftSetting] = [
    .treatAllWarnings(as: .error),
]

let package = Package(
    name: "GameCore",
    platforms: [.iOS("26.0"), .macOS("26.0")],
    products: [
        // Clients import the module they need: CoreContracts for shared types, GameCore for Simulation.
        .library(
            name: "GameCore",
            targets: ["CoreContracts", "RoadNetwork", "TrafficAI", "PoliceAI", "Enforcement", "GameCore"]
        ),
    ],
    targets: [
        // Shared types and protocols. Owner: technical-architect only.
        .target(name: "CoreContracts", exclude: ["README.md"], swiftSettings: strict),
        // Road graph built from route files; implements RoadQuerying.
        .target(name: "RoadNetwork", dependencies: ["CoreContracts"], swiftSettings: strict),
        // Traffic AI, police AI and enforcement cameras: separate modules that only see CoreContracts,
        // so each is tested against a fake road (RoadQuerying) without the rest of the game.
        .target(name: "TrafficAI", dependencies: ["CoreContracts"], swiftSettings: strict),
        .target(name: "PoliceAI", dependencies: ["CoreContracts"], swiftSettings: strict),
        .target(name: "Enforcement", dependencies: ["CoreContracts"], swiftSettings: strict),
        // Orchestrator: vehicle dynamics, contact, scoring, modes, Simulation (the headless entry point).
        .target(
            name: "GameCore",
            dependencies: ["CoreContracts", "RoadNetwork", "TrafficAI", "PoliceAI", "Enforcement"],
            swiftSettings: strict
        ),

        // Shared fakes for tests (e.g. StraightRoad: RoadQuerying). Owner: qa-engineer. Never linked into the app.
        .target(name: "CoreTestSupport", dependencies: ["CoreContracts"], path: "Tests/CoreTestSupport", swiftSettings: strict),

        .testTarget(name: "CoreContractsTests", dependencies: ["CoreContracts", "CoreTestSupport"], swiftSettings: strict),
        .testTarget(name: "CoreTestSupportTests", dependencies: ["CoreTestSupport", "CoreContracts"], swiftSettings: strict),
        .testTarget(name: "RoadNetworkTests", dependencies: ["RoadNetwork", "CoreContracts", "CoreTestSupport"], swiftSettings: strict),
        .testTarget(name: "TrafficAITests", dependencies: ["TrafficAI", "CoreContracts", "CoreTestSupport"], swiftSettings: strict),
        .testTarget(name: "PoliceAITests", dependencies: ["PoliceAI", "CoreContracts", "CoreTestSupport"], swiftSettings: strict),
        .testTarget(name: "EnforcementTests", dependencies: ["Enforcement", "CoreContracts", "CoreTestSupport"], swiftSettings: strict),
        .testTarget(name: "GameCoreTests", dependencies: ["GameCore", "CoreContracts", "CoreTestSupport"], swiftSettings: strict),
    ]
)
