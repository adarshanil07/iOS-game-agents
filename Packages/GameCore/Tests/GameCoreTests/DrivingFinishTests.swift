// Owner: gameplay-engineer (T-058a fix round 1). The end of the route is not a wall to a car driving forwards over it.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

@Suite struct DrivingFinishTests {
    let graph: RoadGraph
    init() throws { graph = try loadR1S1Graph() }

    /// Fastest car in data/tuning/cars.json (Nightjar, 70 m/s) so every speed below is reachable and held.
    static let car: CarID = "nightjar"
    static let speeds: [Double] = [30, 44, 70]
    static let phases = 12

    func makeSim() throws -> Simulation {
        var s = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", car: Self.car, seed: 1_406_001),
                               tuning: emptyRoadTuning(), road: graph)
        for _ in 0..<(60 * 4) where s.state.phase != .running { _ = s.step(input: .neutral, dt: s.tickRate.dt) }
        return s
    }

    /// Drives one approach to the end of rt20 and asserts a clean finish. `angle` is the heading error in radians.
    func approach(lane: Int, speed: Double, phase: Int, angle: Double) throws {
        var s = try makeSim()
        let rt20 = RoadID("rt20")
        let length = graph.geometricLength(of: rt20)
        let perTick = speed / 60
        let back = 8 + perTick * Double(phase) / Double(Self.phases)
        let end = try #require(graph.pose(on: LaneRef(road: rt20, lane: lane), atDistance: length))
        let along = DMath.forward(yaw: end.yaw)
        // The path crosses the lane centre 4 m before the end (start 8 m back), so an angled approach stays inside the lane.
        let heading = DMath.forward(yaw: end.yaw + angle)
        let aim = Vec3(end.position.x - along.x * 4, end.position.y, end.position.z - along.y * 4)
        let start = Vec3(aim.x - heading.x * (back - 4), aim.y, aim.z - heading.y * (back - 4))
        s.placePlayer(Pose(position: start, yaw: end.yaw + angle), speedMps: speed)
        var events: [GameEvent] = []
        var arrival = 0.0
        for _ in 0..<(60 * 4) {
            guard s.state.phase == .running else { break }
            arrival = s.state.player.speedMps
            events += s.tick(PlayerInput(steer: 0, throttle: s.state.player.speedMps < speed ? 1 : 0, brake: 0))
        }
        let label = "lane \(lane) speed \(speed) phase \(phase) angle \(angle)"
        #expect(s.state.phase == .ended(.finished), "\(label): \(s.state.phase) \(events.contacts) dist \(s.state.route.distanceAlongMetres) total \(s.state.route.totalMetres) pos \(s.state.player.pose.position) v \(s.state.player.speedMps) rp \(String(describing: graph.routePosition(of: s.state.player.pose.position)))")
        #expect(events.contacts.allSatisfy { $0.severity == .scrape }, "\(label): \(events.contacts)")
        #expect(events.contacts.isEmpty, "\(label): \(events.contacts)")
        #expect(events.resets.isEmpty, "\(label)")
        #expect(s.state.penalties.isEmpty, "\(label): \(s.state.penalties)")
        #expect(arrival >= speed * 0.97, "\(label): arrived at \(arrival)")
    }

    @Test("T-058a: every rt20 lane finishes cleanly at 30, 44 and 70 m/s from every tick phase")
    func finishesAtSpeed() throws {
        for lane in 0..<graph.lanes(of: RoadID("rt20")).count {
            for speed in Self.speeds {
                for phase in 0..<Self.phases { try approach(lane: lane, speed: speed, phase: phase, angle: 0) }
            }
        }
    }

    @Test("T-058a: arriving at the finish at 10 degrees within the lane finishes cleanly too")
    func finishesAngled() throws {
        let angle = 10 * DMath.pi / 180
        for lane in 0..<graph.lanes(of: RoadID("rt20")).count {
            for speed in Self.speeds {
                for phase in 0..<Self.phases {
                    try approach(lane: lane, speed: speed, phase: phase, angle: angle)
                    try approach(lane: lane, speed: speed, phase: phase, angle: -angle)
                }
            }
        }
    }
}
