// Owner: gameplay-engineer (T-118). Drives along every r1s1 left and right drivable edge; no spot may pin the car.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

@Suite struct DrivingEdgeSweepTests {
    let graph: RoadGraph
    init() throws { graph = try loadR1S1Graph() }

    /// A car rubbing an edge for 5 s, braked to a stop (3 s) and then held on the brake with the wheel still held (4 s: reverse) must back
    /// at least `minTravel` metres away from where it stopped. Coasting under braking cannot pass; a pin (BUG-T098b-1) leaves it at 0.
    static let minTravel = 1.0

    @Test("T-118: rubbing each route road's left and right edge never pins the car (reverse always frees it)")
    func noEdgeOfR1S1PinsTheCar() throws {
        var s = try Simulation(setup: driveSetup(mode: .freeRoam, section: "r1s1", seed: 1_406_001), tuning: emptyRoadTuning(), road: graph)
        for _ in 0..<(60 * 4) where s.state.phase != .running { _ = s.step(input: .neutral, dt: s.tickRate.dt) }
        var pinned: [String] = []
        var untouched: [String] = []
        var trials = 0
        for road in graph.roadIDs where graph.role(of: road) == .route {
            let length = graph.geometricLength(of: road)
            let lanes = graph.lanes(of: road)
            guard !lanes.isEmpty, length > 60 else { continue }
            var d = 20.0
            while d < length - 40 {
                for left in [true, false] {
                    let lane = left ? 0 : lanes.count - 1
                    guard let base = graph.pose(on: LaneRef(road: road, lane: lane), atDistance: d) else { continue }
                    // Centre 0.45 m inside the lane edge; the held wheel steers the car into the edge wall.
                    let inset = lanes[lane].widthMetres / 2 - 0.45
                    let side = DMath.right(yaw: base.yaw) * (left ? -inset : inset)
                    var pose = base
                    pose.position = Vec3(base.position.x + side.x, base.position.y, base.position.z + side.y)
                    s.placePlayer(pose, speedMps: 12)
                    // The rub phase must really touch the wall (a barrier contact event), else the trial proves nothing.
                    var touched = false
                    for _ in 0..<(60 * 5) {
                        let events = s.tick(PlayerInput(steer: left ? -0.12 : 0.12, throttle: 0.6, brake: 0))
                        if events.contacts.contains(where: { $0.other == .barrier }) || RoadEdges.offRoadPoint(s.state.player, road: graph) != nil { touched = true }
                    }
                    // Recovery with the wheel still held: brake to a stop, then keep braking so the car reverses. It must back away by a clear margin.
                    let wheel = left ? -0.12 : 0.12
                    for _ in 0..<(60 * 3) { _ = s.tick(PlayerInput(steer: wheel, throttle: 0, brake: 1)) }
                    let from = Plan.xz(s.state.player.pose.position)
                    var farthest = 0.0
                    for _ in 0..<(60 * 4) {
                        _ = s.tick(PlayerInput(steer: wheel, throttle: 0, brake: 1))
                        let delta = Plan.xz(s.state.player.pose.position) - from
                        farthest = max(farthest, dot(delta, delta).squareRoot())
                    }
                    // A trial whose car never met the wall (a bend carries the held wheel away from it) proves nothing: not counted.
                    guard touched else { untouched.append("\(road.rawValue) d=\(Int(d)) \(left ? "left" : "right")"); continue }
                    trials += 1
                    if farthest < Self.minTravel { pinned.append("\(road.rawValue) d=\(Int(d)) \(left ? "left" : "right") at \(s.state.player.pose.position)") }
                }
                d += 90
            }
        }
        #expect(trials > 40, "only \(trials) trials")
        #expect(untouched.count * 10 <= trials, "too many trials never touched the wall: \(untouched)")
        #expect(pinned.isEmpty, "pinned: \(pinned)")
    }

    @Test("T-118: a car placed overlapping the edge wall can still drive away (no pose is pinned for good)")
    func aCarOverlappingTheWallCanLeave() throws {
        var s = try Simulation(setup: driveSetup(mode: .freeRoam, section: "r1s1", seed: 1_406_001), tuning: emptyRoadTuning(), road: graph)
        for _ in 0..<(60 * 4) where s.state.phase != .running { _ = s.step(input: .neutral, dt: s.tickRate.dt) }
        let road = RoadID("rt01")
        let base = try #require(graph.pose(on: LaneRef(road: road, lane: 0), atDistance: 20))
        let side = DMath.right(yaw: base.yaw) * -(graph.lanes(of: road)[0].widthMetres / 2 - 0.3)
        var pose = base
        pose.position = Vec3(base.position.x + side.x, base.position.y, base.position.z + side.y)
        s.placePlayer(pose, speedMps: 0)
        #expect(RoadEdges.offRoadPoint(s.state.player, road: graph) != nil, "the start must overlap the wall")
        for _ in 0..<(60 * 3) { _ = s.tick(PlayerInput(steer: 0, throttle: 1, brake: 0)) }
        let delta = Plan.xz(s.state.player.pose.position) - Plan.xz(pose.position)
        #expect(dot(delta, delta).squareRoot() > 5)
    }

    @Test("T-118: a fast car overlapping a wall at an angle does not tunnel through it")
    func anOverlappingFastCarDoesNotTunnel() throws {
        var s = try Simulation(setup: driveSetup(mode: .freeRoam, section: "r1s1", seed: 1_406_001), tuning: emptyRoadTuning(), road: graph)
        for _ in 0..<(60 * 4) where s.state.phase != .running { _ = s.step(input: .neutral, dt: s.tickRate.dt) }
        let road = RoadID("rt01")
        for yawOffset in [-0.8, -0.4, -0.15, 0.15, 0.4, 0.8] {
            let base = try #require(graph.pose(on: LaneRef(road: road, lane: 0), atDistance: 40))
            let side = DMath.right(yaw: base.yaw) * -(graph.lanes(of: road)[0].widthMetres / 2)
            var pose = base
            pose.position = Vec3(base.position.x + side.x, base.position.y, base.position.z + side.y)
            pose.yaw += yawOffset
            s.placePlayer(pose, speedMps: 30)
            let start = RoadEdges.overlapDepth(s.state.player, road: graph)
            #expect(start > 0, "the start must overlap the wall")
            var deepest = 0.0
            for _ in 0..<60 {
                _ = s.tick(PlayerInput(steer: 0, throttle: 1, brake: 0))
                deepest = max(deepest, RoadEdges.overlapDepth(s.state.player, road: graph))
            }
            #expect(deepest <= start + 1.0, "yaw \(yawOffset): overlap grew from \(start) to \(deepest)")
        }
    }
}
