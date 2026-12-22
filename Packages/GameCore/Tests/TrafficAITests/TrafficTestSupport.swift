// Owner: gameplay-engineer (T-024). Shared helpers for the TrafficAI tests.
import Foundation
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

/// `<repo>/data/tuning`, found from this file's path (works in `swift test` and the simulator).
let trafficTuningDirectory = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "data/tuning")

let mphToMps = 0.44704

/// The real `traffic.json`, optionally edited by a test (so every number still starts from the data file).
func realTrafficTuning(_ edit: (inout TrafficTuning) -> Void = { _ in }) throws -> TrafficTuning {
    var tuning = try TuningLoader(source: .directory(trafficTuningDirectory)).load(TrafficTuning.self)
    edit(&tuning)
    return tuning
}

/// A director plus everything `step` needs, driven one fixed tick at a time on a `StraightRoad`.
struct Harness {
    var director: TrafficDirector
    var rng: SeededGenerator
    var ids = VehicleIDAllocator()
    var road: StraightRoad
    var player: VehicleState
    var viewRange: Double
    var viewHalfAngle: Double
    var tick: UInt64 = 0
    let dt = TickRate.standard.dt

    /// - Parameters:
    ///   - playerDistance: metres from the road start. The player drives in lane 1 at `playerSpeed`.
    ///   - viewRange: a short range keeps spawn points (250 m or more away) out of the cone.
    init(tuning: TrafficTuning? = nil, tags: TrafficRoadTags? = nil, seed: UInt64 = 7, road: StraightRoad = StraightRoad(lengthMetres: 20_000),
         playerDistance: Double = 1000, playerSpeed: Double = 0, playerLane: Int = 1, viewRange: Double = 100,
         viewHalfAngle: Double = 0.6) throws {
        let tuning = try tuning ?? realTrafficTuning()
        let tags = tags ?? TrafficRoadTags(classByRoad: [road.road: .primary])
        director = try TrafficDirector(tuning: tuning, mphToMps: mphToMps, tags: tags)
        rng = SeededGenerator.stream(.traffic, seed: seed)
        self.road = road
        player = testPlayer(at: Vec3(road.laneCentreX(playerLane), 0, -playerDistance), speedMps: playerSpeed)
        self.viewRange = viewRange
        self.viewHalfAngle = viewHalfAngle
    }

    var playerDistance: Double { -player.pose.position.z }

    @discardableResult
    mutating func step() -> [GameEvent] {
        let previous = player
        player.pose.position.z -= player.speedMps * dt
        var world = testTick(road: road, player: player, tick: tick)
        world.previousPlayer = previous
        world.view = ViewCone(apex: player.pose.position, yaw: 0, halfAngleRadians: viewHalfAngle, rangeMetres: viewRange)
        tick += 1
        return director.step(world, police: [], ids: &ids, rng: &rng)
    }

    /// Runs only the spawn call of one tick (everything `step` does before it, then `spawn` per frame) and returns how many numbers
    /// it drew from the RNG, counted by replaying a copy of the generator until it reaches the same state.
    mutating func spawnDraws() -> Int {
        guard let config = director.config else { return 0 }
        let previous = player
        player.pose.position.z -= player.speedMps * dt
        var world = testTick(road: road, player: player, tick: tick)
        world.previousPlayer = previous
        world.view = ViewCone(apex: player.pose.position, yaw: 0, halfAngleRadians: viewHalfAngle, rangeMetres: viewRange)
        tick += 1
        director.gatherObstacles(world, police: [], config: config)
        director.ensureJoints(world)
        director.updateFrames(world, config: config, player: director.obstacles.first(where: \.isPlayer))
        var events: [GameEvent] = []
        var counted = 0
        for k in director.frames.indices {
            var replay = rng
            director.spawn(world, config: config, frame: director.frames[k], ids: &ids, rng: &rng, events: &events)
            while replay != rng, counted < 1000 { _ = replay.next(); counted += 1 }
        }
        return counted
    }

    /// Distance along the road of a published vehicle.
    func distance(of vehicle: VehicleState) -> Double { -vehicle.pose.position.z }

    func laneIndex(of vehicle: VehicleState) -> Int { vehicle.lane?.lane ?? -1 }
}

extension TrafficTuning {
    /// Turns the random lane changes off, for tests about following and spawning only.
    mutating func noLaneChanges() { laneChange.chancePer10Seconds = 0 }
}

func trafficType(_ vehicle: VehicleState) -> String {
    if case .traffic(let type) = vehicle.kind { return type }
    return ""
}
