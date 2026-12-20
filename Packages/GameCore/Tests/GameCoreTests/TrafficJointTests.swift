// Owner: gameplay-engineer (T-063). Traffic on r1s1 keeps its line across road joints, lane drops and widenings.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

@Suite struct TrafficJointTests {
    /// The fastest sideways motion of a normal lane change is the smoothstep peak, 1.5 * laneWidth / duration, per tick.
    /// 30% extra covers the bend of the road over one tick.
    static let maxSidewaysPerTick = 1.5 * 3.65 / 2.0 / 60 * 1.3

    struct Worst { var vehicle: VehicleID; var tick: UInt64; var sideways: Double; var at: Vec3 }

    struct Scan {
        var worst: Worst?
        var vanishedInView: [String] = []
        var penalties = 0
        var finished = false
    }

    /// Drives the autopilot over r1s1 with traffic and watches every non-player vehicle tick by tick.
    func scan(trafficSeed: UInt64, van: UInt64, graph: RoadGraph) throws -> Scan {
        let tuning = try loadTuning()
        var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", seed: trafficSeed, vanSeed: van), tuning: tuning, road: graph)
        var ap = AutopilotPort(road: graph)
        let halfAngle = tuning.view.chase.verticalFovDegreesAtTopSpeed * DMath.pi / 180
        let range = tuning.traffic.spawnAheadMinMetres
        var scan = Scan()
        var last: [VehicleID: Pose] = [:]
        for _ in 0..<(60 * 400) {
            let before = sim.state.player.pose
            let events = sim.tick(ap.input(sim.state))
            var now: [VehicleID: Pose] = [:]
            for v in sim.state.vehicles where v.id != sim.state.player.id {
                now[v.id] = v.pose
                guard let old = last[v.id] else { continue }
                let yaw = (old.yaw + v.pose.yaw) / 2
                let dx = v.pose.position.x - old.position.x, dz = v.pose.position.z - old.position.z
                let sideways = abs(dx * DMath.cos(yaw) - dz * DMath.sin(yaw))
                if sideways > (scan.worst?.sideways ?? 0) { scan.worst = Worst(vehicle: v.id, tick: sim.state.tick, sideways: sideways, at: v.pose.position) }
            }
            for case .vehicleDespawned(let id) in events {
                guard let pose = last[id] else { continue }
                let dx = pose.position.x - before.position.x, dz = pose.position.z - before.position.z
                let distance = (dx * dx + dz * dz).squareRoot()
                let ahead = (dx * -DMath.sin(before.yaw) + dz * -DMath.cos(before.yaw)) / max(distance, 1e-9)
                if distance <= range, ahead >= DMath.cos(halfAngle) {
                    scan.vanishedInView.append("\(id) at tick \(sim.state.tick) \(distance) m ahead of the player")
                }
            }
            last = now
            if case .ended = sim.state.phase { break }
        }
        scan.penalties = sim.state.penalties.count
        scan.finished = sim.state.phase == .ended(.finished)
        return scan
    }

    @Test("T-063: no vehicle on r1s1 moves sideways faster than in a normal lane change, and none vanishes in view, over whole runs for two van seeds and three traffic seeds")
    func noSidewaysStepsAndNoVanishing() throws {
        let graph = try loadR1S1Graph()
        var failures: [String] = []
        for van in [UInt64(11), 987_654] {
            for seed in [UInt64(1_406_001), 1, 2] {
                let r = try scan(trafficSeed: seed, van: van, graph: graph)
                if let w = r.worst, w.sideways > Self.maxSidewaysPerTick {
                    failures.append("van \(van) seed \(seed): \(w.sideways) m sideways in one tick, vehicle \(w.vehicle) tick \(w.tick) at \(w.at)")
                }
                if !r.vanishedInView.isEmpty { failures.append("van \(van) seed \(seed): vanished in view \(r.vanishedInView.prefix(3))") }
                if seed == 1_406_001 { #expect(r.finished && r.penalties == 0, "van \(van): finished \(r.finished) penalties \(r.penalties)") }
            }
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}
