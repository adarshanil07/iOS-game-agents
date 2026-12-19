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
        return PlayerInput(steer: max(-1, min(1, -error * 2)), throttle: player.speedMps < cruise ? 0.6 : 0, brake: 0)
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
