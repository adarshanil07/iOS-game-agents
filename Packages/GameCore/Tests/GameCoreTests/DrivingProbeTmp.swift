import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

@Suite struct DrivingProbeTmp {
    @Test func probe() throws {
        let graph = try loadR1S1Graph()
        var s = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", seed: 1_406_001), tuning: emptyRoadTuning(), road: graph)
        for _ in 0..<(60 * 4) where s.state.phase != .running { _ = s.step(input: .neutral, dt: s.tickRate.dt) }
        let from = RoadID("rt14")
        let length = graph.geometricLength(of: from)
        s.placePlayer(try #require(graph.pose(on: LaneRef(road: from, lane: 0), atDistance: length - 60)), speedMps: 22)
        for i in 0..<(60 * 8) {
            _ = s.tick(PlayerInput(steer: 0, throttle: 1, brake: 0))
            if i >= 340 && i < 372 || i % 30 == 0 { let p = s.state.player; print("T", i, p.pose.position, p.pose.yaw, p.speedMps, RoadEdges.offRoadPoint(p, road: graph) as Any) }
        }
        let rec: [PlayerInput] = [PlayerInput(steer: 1, throttle: 1, brake: 0), PlayerInput(steer: 0, throttle: 0, brake: 1), PlayerInput(steer: 0.6, throttle: 1, brake: 0)]
        for (k, inp) in rec.enumerated() { for i in 0..<180 { _ = s.tick(inp); if i % 15 == 0 { let q = s.state.player; print("B", k, i, q.pose.position, q.speedMps, q.pose.yaw, RoadEdges.offRoadPoint(q, road: graph) as Any) } } }
        let p = s.state.player
        let c = p.pose.position
        for dx in stride(from: -3.0, through: 3.0, by: 1.0) { var row = ""
            for dz in stride(from: -3.0, through: 3.0, by: 1.0) {
                row += graph.locate(Vec3(c.x+dx, c.y, c.z+dz), maxDistance: 0.5) == nil ? "." : "#" }
            print("G", row) }
        for dx in stride(from: -6.0, through: 6.0, by: 1.0) { var row = ""
            for dz in stride(from: -6.0, through: 6.0, by: 0.5) {
                row += graph.locate(Vec3(c.x+dx, c.y, c.z+dz), maxDistance: 0.5) == nil ? "." : "#" }
            print("G2", row) }
        for dz in stride(from: -6.0, through: 6.0, by: 0.5) { let l = graph.locate(Vec3(c.x-3, c.y, c.z+dz), maxDistance: 0.5); print("L", dz, l?.lane.road.rawValue ?? "-", l?.lane.lane ?? -1, l?.distance ?? -1) }
        let f = DMath.forward(yaw: p.pose.yaw)
        print("fwd", f)
        for step in [-0.5,-0.1,-0.01,0.01,0.1,0.5,1.0] { var m = p; m.pose.position.x += f.x*step; m.pose.position.z += f.y*step
            m.speedMps = step > 0 ? 1 : -1
            print("M", step, RoadEdges.offRoadPoint(m, road: graph) as Any) }
        for dy in [-0.05,-0.02,0.02,0.05] { var m = p; m.pose.yaw += dy; print("Y", dy, RoadEdges.offRoadPoint(m, road: graph) as Any) }
        print("car", p.size, graph.locate(c, maxDistance: 0.5) as Any)
    }
}
