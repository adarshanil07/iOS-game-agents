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

    /// A car rubbing an edge for 5 s and then asked to back away for 3 s must have moved at least `minTravel` metres in total over the
    /// last 4 s (the 3 s of braking and the second before). A pin (BUG-T098b-1) leaves it at 0.
    static let minTravel = 0.5

    @Test("T-118: rubbing each route road's left and right edge never pins the car (reverse always frees it)")
    func noEdgeOfR1S1PinsTheCar() throws {
        var s = try Simulation(setup: driveSetup(mode: .freeRoam, section: "r1s1", seed: 1_406_001), tuning: emptyRoadTuning(), road: graph)
        for _ in 0..<(60 * 4) where s.state.phase != .running { _ = s.step(input: .neutral, dt: s.tickRate.dt) }
        var pinned: [String] = []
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
                    // Centre 0.45 m inside the lane edge (the car side is 0.43 m outside it, inside the 0.5 m slack); the wheel drifts outward so the car rubs the edge wall.
                    let inset = lanes[lane].widthMetres / 2 - 0.45
                    let side = DMath.right(yaw: base.yaw) * (left ? -inset : inset)
                    var pose = base
                    pose.position = Vec3(base.position.x + side.x, base.position.y, base.position.z + side.y)
                    s.placePlayer(pose, speedMps: 12)
                    for _ in 0..<(60 * 5) { _ = s.tick(PlayerInput(steer: left ? -0.04 : 0.04, throttle: 0.6, brake: 0)) }
                    let from = Plan.xz(s.state.player.pose.position)
                    var farthest = 0.0
                    for _ in 0..<(60 * 4) {
                        _ = s.tick(PlayerInput(steer: 0, throttle: 0, brake: 1))
                        let delta = Plan.xz(s.state.player.pose.position) - from
                        farthest = max(farthest, dot(delta, delta).squareRoot())
                    }
                    trials += 1
                    if farthest < Self.minTravel { pinned.append("\(road.rawValue) d=\(Int(d)) \(left ? "left" : "right") at \(s.state.player.pose.position)") }
                }
                d += 90
            }
        }
        #expect(trials > 40, "only \(trials) trials")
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
}
