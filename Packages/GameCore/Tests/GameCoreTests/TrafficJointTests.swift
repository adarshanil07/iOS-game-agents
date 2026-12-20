// Owner: gameplay-engineer (T-063). Traffic on r1s1 keeps its line across road joints, lane drops and widenings.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

@Suite struct TrafficJointTests {
    /// The fastest sideways motion of a normal lane change is the smoothstep peak, 1.5 * laneWidth / duration, per tick.
    /// A little extra covers the bend of the road over one tick.
    static let maxSidewaysPerTick = 1.5 * 3.65 / 2.0 / 60 * 1.3

    struct Step { var vehicle: VehicleID; var tick: UInt64; var sideways: Double; var at: Vec3; var detail = "" }

    /// Runs the autopilot over r1s1 and returns the largest sideways step of any non-player vehicle, per run.
    func scan(trafficSeed: UInt64, van: UInt64, graph: RoadGraph) throws -> (worst: Step?, penalties: Int, finished: Bool) {
        var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", seed: trafficSeed, vanSeed: van),
                                 tuning: loadTuning(), road: graph)
        var ap = AutopilotPort(road: graph)
        var last: [VehicleID: Pose] = [:]
        var lastLane: [VehicleID: LaneRef?] = [:]
        var worst: Step?
        for _ in 0..<(60 * 400) {
            _ = sim.tick(ap.input(sim.state))
            var now: [VehicleID: Pose] = [:]
            var nowLane: [VehicleID: LaneRef?] = [:]
            for v in sim.state.vehicles where v.id != sim.state.player.id {
                now[v.id] = v.pose; nowLane[v.id] = v.lane
                guard let before = last[v.id] else { continue }
                let yaw = (before.yaw + v.pose.yaw) / 2
                let dx = v.pose.position.x - before.position.x, dz = v.pose.position.z - before.position.z
                let sideways = abs(dx * -DMath.cos(yaw) + dz * DMath.sin(yaw))
                if sideways > (worst?.sideways ?? 0) { worst = Step(vehicle: v.id, tick: sim.state.tick, sideways: sideways, at: v.pose.position, detail: "\(String(describing: lastLane[v.id])) -> \(String(describing: v.lane)) from \(before.position) yaw \(before.yaw) to yaw \(v.pose.yaw) v \(v.speedMps)") }
            }
            last = now; lastLane = nowLane
            if case .ended = sim.state.phase { break }
        }
        return (worst, sim.state.penalties.count, sim.state.phase == .ended(.finished))
    }

    @Test("T-063: no vehicle on r1s1 moves sideways faster than in a normal lane change, over a whole run, for two van seeds and several traffic seeds")
    func noSidewaysSteps() throws {
        let graph = try loadR1S1Graph()
        var failures: [String] = []
        for van in [UInt64(11), 987_654] {
            for seed in [UInt64(1_406_001), 1, 2, 3] {
                let r = try scan(trafficSeed: seed, van: van, graph: graph)
                if let w = r.worst, w.sideways > Self.maxSidewaysPerTick {
                    let road = graph.locate(w.at, maxDistance: 20)
                    failures.append("van \(van) seed \(seed): \(w.sideways) m at tick \(w.tick) \(String(describing: road?.lane)) d \(String(describing: road?.distance))")
                }
                print("T63 \(r.worst.map { "\($0.vehicle) tick \($0.tick) \($0.detail)" } ?? "") van \(van) seed \(seed) worst \(r.worst?.sideways ?? 0) penalties \(r.penalties) finished \(r.finished)")
            }
        }
        #expect(failures.isEmpty, "\(failures)")
    }
}
