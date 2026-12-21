// Owner: gameplay-engineer (T-023). Shared helpers for the driving tests.
import Foundation
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

let driveGameClock = GameClock(weekday: 2, secondsSinceMidnight: 50_400)

func loadTuning(_ edit: (inout CoreTuning) -> Void = { _ in }) throws -> CoreTuning {
    var tuning = try CoreTuning.load(TuningLoader(source: .directory(repoTuning)))
    edit(&tuning)
    return tuning
}

/// Runs with no traffic, so a test sees only the driving rules.
func emptyRoadTuning() throws -> CoreTuning {
    try loadTuning { $0.traffic.maxActiveVehicles = 0 }
}

func driveSetup(mode: GameMode = .timeTrial, section: String = "t1s1", car: CarID = "nippy", ranked: Bool = false,
                seed: UInt64 = 7, vanSeed: UInt64? = nil) -> RunSetup {
    RunSetup(mode: mode, sections: [SectionID(section)], car: car, ranked: ranked, seed: seed, gameClock: driveGameClock,
             vanSeed: vanSeed)
}

/// A simulation on a straight road with no traffic, already past the countdown.
func runningSim(road: StraightRoad = StraightRoad(lengthMetres: 20_000), setup: RunSetup = driveSetup(),
                tuning: CoreTuning? = nil) throws -> Simulation {
    var sim = try Simulation(setup: setup, tuning: tuning ?? emptyRoadTuning(), road: road)
    let ticks = Int(sim.tickRate.hz) * 4
    for _ in 0..<ticks where sim.state.phase != .running { _ = sim.step(input: .neutral, dt: sim.tickRate.dt) }
    return sim
}

extension Simulation {
    @discardableResult
    mutating func tick(_ input: PlayerInput = .neutral, count: Int = 1) -> [GameEvent] {
        var all: [GameEvent] = []
        for _ in 0..<count { all += step(input: input, dt: tickRate.dt) }
        return all
    }
}

let fullThrottle = PlayerInput(steer: 0, throttle: 1, brake: 0)
let fullBrake = PlayerInput(steer: 0, throttle: 0, brake: 1)

func loadR1S1Graph() throws -> RoadGraph {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }     // <repo>/Packages/GameCore/Tests/GameCoreTests/<file> -> <repo>
    return try RoadGraph(routeFile: try Data(contentsOf: url.appendingPathComponent("data/routes/r1s1.route.json")))
}

extension Array where Element == GameEvent {
    var contacts: [GameEvent.Contact] { compactMap { if case .contact(let c) = $0 { c } else { nil } } }
    var tickets: [Penalty] { compactMap { if case .ticket(let p) = $0 { p } else { nil } } }
    var flashes: [CameraID] { compactMap { if case .cameraFlash(let id) = $0 { id } else { nil } } }
    var legalPasses: [CameraID] { compactMap { if case .cameraPassedLegally(let id) = $0 { id } else { nil } } }
    var resets: [GameEvent.ResetReason] { compactMap { if case .playerReset(let r) = $0 { r } else { nil } } }
}

/// x^0.6 from square roots only (x^0.5 * x^0.125 = x^0.625, close enough for a bot).
func pow3over5(_ x: Double) -> Double { let r = x.squareRoot(); return r * r.squareRoot().squareRoot() }

/// Bot helper shared by the route bots: the steering input for a heading error (inverts the |u|^1.625 curve).
func botSteer(error: Double) -> Double { (error > 0 ? -1 : 1) * min(1, pow3over5(abs(error) * 3)) }

/// Slowest speed the bends ahead allow (0.55 g laterally), reachable with 5 m/s^2 of braking, looking 120 m ahead.
func bendSpeedLimit(graph: RoadGraph, lane: LaneRef, progress: Double) -> Double {
    var limit = Double.infinity
    for d in stride(from: 20.0, through: 120.0, by: 20) {
        guard let a = graph.pose(on: lane, atDistance: progress + d - 20),
              let b = graph.pose(on: lane, atDistance: progress + d) else { break }
        let curvature = max(abs(DMath.wrap(b.yaw - a.yaw)) / 20, 1e-4)
        let corner = max(7, (0.55 * DMath.standardGravity / curvature).squareRoot())
        limit = min(limit, (corner * corner + 2 * 5 * (d - 20)).squareRoot())
    }
    return limit
}

/// A test driver that steers along one lane of a road: pure pursuit with a look-ahead, gas up to a cruising speed.
/// It tracks its own progress along the lane, so a nearby crossing road cannot confuse it.
struct LaneFollower {
    let graph: RoadGraph
    var lane: LaneRef
    var cruise: Double
    var lookAhead = 8.0
    private(set) var progress = 0.0

    init(graph: RoadGraph, lane: LaneRef, cruise: Double) { self.graph = graph; self.lane = lane; self.cruise = cruise }

    mutating func input(for player: VehicleState) -> PlayerInput {
        let here = player.pose.position
        // Progress: the nearest lane point within a short window ahead of the last one.
        var best = progress, bestDistance = Double.infinity
        var d = progress
        while d <= progress + 12 {
            if let p = graph.pose(on: lane, atDistance: d) {
                let dist = (p.position.x - here.x) * (p.position.x - here.x) + (p.position.z - here.z) * (p.position.z - here.z)
                if dist < bestDistance { bestDistance = dist; best = d }
            }
            d += 0.5
        }
        progress = best
        guard let target = graph.pose(on: lane, atDistance: progress + lookAhead) else { return .neutral }
        let desired = DMath.atan2(-(target.position.x - here.x), -(target.position.z - here.z))
        let error = DMath.wrap(desired - player.pose.yaw)
        // T-095: the car now has slip and grip limits, so the bot (a) inverts the steering response curve
        // (|u|^1.625) to get a proportional wheel, and (b) slows for bends: pure-pursuit curvature, 0.5 g lateral.
        let magnitude = min(1, pow3over5(abs(error) * 3))
        let cornerSpeed = bendSpeedLimit(graph: graph, lane: lane, progress: progress)
        let targetSpeed = min(cruise, cornerSpeed)
        let over = player.speedMps - targetSpeed
        return PlayerInput(steer: (error > 0 ? -1 : 1) * magnitude,
                           throttle: over < 0 ? 0.6 : 0, brake: over > 1.5 ? min(1, over / 6) : 0)
    }
}

/// A test driver that follows the route carriageway of a loaded section, road by road, at a cruising speed.
struct RouteFollower {
    let graph: RoadGraph
    let roads: [RoadID]
    var cruise: Double
    var laneIndex: Int
    private var index = 0
    private var follower: LaneFollower

    init(graph: RoadGraph, cruise: Double, laneIndex: Int = 1) {
        self.graph = graph; self.cruise = cruise; self.laneIndex = laneIndex
        roads = graph.sections.flatMap(\.routePath.roads)
        follower = LaneFollower(graph: graph, lane: LaneRef(road: roads[0], lane: 0), cruise: cruise)
        follower = LaneFollower(graph: graph, lane: lane(of: 0), cruise: cruise)
    }

    private func lane(of i: Int) -> LaneRef {
        LaneRef(road: roads[i], lane: min(laneIndex, graph.lanes(of: roads[i]).count - 1))
    }

    var finished: Bool { index >= roads.count }

    mutating func input(for player: VehicleState) -> PlayerInput {
        guard index < roads.count else { return fullBrake }
        if follower.progress >= graph.geometricLength(of: roads[index]) - 2 {
            index += 1
            guard index < roads.count else { return fullBrake }
            follower = LaneFollower(graph: graph, lane: lane(of: index), cruise: cruise)
        }
        return follower.input(for: player)
    }
}
