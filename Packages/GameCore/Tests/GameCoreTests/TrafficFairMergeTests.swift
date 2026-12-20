// Owner: gameplay-engineer (T-072). A careful driver is not hit by traffic where rt14 (3 lanes) ends in rt15 (2 lanes), about 3.8 km.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

@Suite struct TrafficFairMergeTests {
    /// Pinned leaderboard seed; the careful driver stays at the limit, brakes for cars ahead and stays in its lane.
    static let seed: UInt64 = 1_406_001

    /// Contacts of one careful run (tick, distance, severity, relative speed).
    func carefulContacts(van: UInt64, traffic: UInt64 = seed) throws -> [String] {
        let graph = try loadR1S1Graph()
        var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", seed: traffic, vanSeed: van), tuning: loadTuning(), road: graph)
        var ap = AutopilotPort(road: graph)
        ap.cruiseFactor = 1.0
        ap.cruiseCap = 100
        var out: [String] = []
        for _ in 0..<(60 * 400) {
            for c in sim.tick(ap.input(sim.state)).contacts {
                out.append("tick \(sim.state.tick) d \(Int(sim.state.route.distanceAlongMetres)) \(c.severity) rel \(c.relativeSpeedMps) \(c.other)")
            }
            if case .ended = sim.state.phase { break }
        }
        return out
    }

    @Test("T-072: a careful driver on seed 1406001 gets no traffic-caused contact at the 3.8 km lane drop, for several van seeds")
    func carefulDriverNotHitAtLaneDrop() throws {
        for van in [UInt64(11), 987_654, 55_446] {
            let contacts = try carefulContacts(van: van)
            #expect(contacts.isEmpty, "van \(van): \(contacts)")
        }
    }
}

extension TrafficFairMergeTests {
    @Test("T-072 trace (diagnostic)", .enabled(if: ProcessInfo.processInfo.environment["T072_TRACE"] != nil))
    func trace() throws {
        let graph = try loadR1S1Graph()
        var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", seed: Self.seed, vanSeed: 11), tuning: loadTuning(), road: graph)
        var ap = AutopilotPort(road: graph)
        ap.cruiseFactor = 1.0; ap.cruiseCap = 100
        var lines: [String] = []
        for _ in 0..<(60 * 400) {
            _ = sim.tick(ap.input(sim.state))
            let d = sim.state.route.distanceAlongMetres
            if d > 3700, d < 3830, sim.state.tick % 15 == 0 {
                let p = sim.state.player
                lines.append("t=\(sim.state.tick) d=\(Int(d)) v=\(Double(Int(p.speedMps*10))/10) road=\(sim.state.player.lane.map { "\($0.road):\($0.lane)" } ?? "-")")
                for v in sim.state.vehicles where v.id != p.id {
                    let dx = v.pose.position.x - p.pose.position.x, dz = v.pose.position.z - p.pose.position.z
                    if dx*dx+dz*dz < 60*60 { lines.append("   \(v.id) dx=\(Int(dx)) dz=\(Int(dz)) v=\(Double(Int(v.speedMps*10))/10) lane=\(v.lane.map { "\($0.road):\($0.lane)" } ?? "-") ind=\(v.indicator)") }
                }
            }
            if d > 3830 { break }
        }
        try lines.joined(separator: "\n").write(toFile: ProcessInfo.processInfo.environment["T072_TRACE"]!, atomically: true, encoding: .utf8)
    }
}

extension TrafficFairMergeTests {
    @Test("geo", .enabled(if: ProcessInfo.processInfo.environment["T072_GEO"] != nil))
    func geo() throws {
        let graph = try loadR1S1Graph()
        var out = ""
        for r in ["rt14", "rt15"] {
            let road = RoadID(r)
            out += "\(r) len \(graph.length(of: road)) lanes \(graph.lanes(of: road).map { "\($0.kind) \($0.widthMetres)" })\n"
            for l in graph.lanes(of: road).indices {
                let ref = LaneRef(road: road, lane: l)
                let e = graph.pose(on: ref, atDistance: graph.length(of: road))!, b = graph.pose(on: ref, atDistance: 0)!
                out += "  lane \(l) start (\(b.position.x),\(b.position.z)) end (\(e.position.x),\(e.position.z)) succ \(graph.successors(of: ref))\n"
            }
        }
        try out.write(toFile: ProcessInfo.processInfo.environment["T072_GEO"]!, atomically: true, encoding: .utf8)
    }
}
