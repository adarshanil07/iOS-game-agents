// Owner: gameplay-engineer (T-120, snippet from the T-101 report). Five minutes of r1s1 autopilot: no two traffic cars overlap and none stalls.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

@Suite struct TrafficR1S1OverlapTests {
    /// Separating-axis test of two plan-view boxes (yaw, length = size.x, width = size.y).
    static func overlap(_ a: VehicleState, _ b: VehicleState) -> Bool {
        func axes(_ v: VehicleState) -> [(Double, Double)] {
            let y = v.pose.yaw
            return [(-DMath.sin(y), -DMath.cos(y)), (DMath.cos(y), -DMath.sin(y))]
        }
        func radius(_ v: VehicleState, _ axis: (Double, Double)) -> Double {
            var r = 0.0
            for (i, a) in axes(v).enumerated() {
                let half = (i == 0 ? v.size.x : v.size.y) / 2
                r += half * abs(a.0 * axis.0 + a.1 * axis.1)
            }
            return r
        }
        let dx = b.pose.position.x - a.pose.position.x, dz = b.pose.position.z - a.pose.position.z
        for axis in axes(a) + axes(b) {
            if abs(dx * axis.0 + dz * axis.1) >= radius(a, axis) + radius(b, axis) { return false }
        }
        return true
    }

    /// True when `other` is in front of `car` within `queueGapMetres` and within a lane's width sideways: `car` is queuing, not stalled.
    static let queueGapMetres = 20.0
    static func isQueuing(_ car: VehicleState, behind other: VehicleState) -> Bool {
        let dx = other.pose.position.x - car.pose.position.x, dz = other.pose.position.z - car.pose.position.z
        let y = car.pose.yaw
        let along = -dx * DMath.sin(y) - dz * DMath.cos(y)
        let side = dx * DMath.cos(y) - dz * DMath.sin(y)
        return along > 0 && along < queueGapMetres && abs(side) < 2
    }

    /// A red or redAmber signal controls the car's own lane and its stop line is within `redApproachMetres` ahead (or just behind the nose).
    static let redApproachMetres = 40.0
    static func redSignalAhead(of car: VehicleState, _ state: RunState, _ graph: some RoadQuerying) -> Bool {
        guard let lane = car.lane, let signal = graph.signal(controlling: lane),
              let aspect = state.signals.first(where: { $0.id == signal.id })?.aspect, aspect == .red || aspect == .redAmber,
              let here = graph.locate(car.pose.position, maxDistance: 6), here.lane.road == lane.road else { return false }
        let remaining = signal.stopLineDistance - here.distance
        return remaining > -3 && remaining < redApproachMetres
    }

    @Test("T-120b: through the rt19 bend the per-step lateral offset on the yaw-continuous normal stays within 1.2 x the cap", arguments: [1, 2, 3, 4, 5, 6] as [UInt64])
    func rt19BendLateralOffsetWithinCap(seed: UInt64) throws {
        let graph = try loadR1S1Graph()
        let tuning = try loadTuning()
        var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", seed: seed, vanSeed: 9), tuning: tuning, road: graph)
        var ap = AutopilotPort(road: graph)
        let dt = 1.0 / 60
        var previous: [VehicleID: Pose] = [:]
        var worst = 0.0, worstRt19 = 0.0, steps = 0, rt19Steps = 0
        for _ in 0..<(60 * 300) {
            _ = sim.tick(ap.input(sim.state))
            for car in sim.state.vehicles {
                guard case .traffic = car.kind else { continue }
                defer { previous[car.id] = car.pose }
                guard let old = previous[car.id], let lane = car.lane else { continue }
                let dx = car.pose.position.x - old.position.x, dz = car.pose.position.z - old.position.z
                guard dx * dx + dz * dz < 100 else { continue }     // a placement, not a step
                let yaw = (old.yaw + car.pose.yaw) / 2
                let side = abs(dx * DMath.cos(yaw) - dz * DMath.sin(yaw))
                let lanes = graph.lanes(of: lane.road)
                let width = lanes.indices.contains(lane.lane) ? lanes[lane.lane].widthMetres : 3.65
                let cap = 1.5 * width / tuning.traffic.laneChange.durationSeconds * dt
                let ratio = side / cap
                worst = max(worst, ratio); steps += 1
                if lane.road.rawValue == "rt19" { worstRt19 = max(worstRt19, ratio); rt19Steps += 1 }
            }
            if case .ended = sim.state.phase { break }
        }
        print("T-120b rt19 measure seed \(seed): max lateral step / cap = \(worstRt19) on rt19 (\(rt19Steps) steps), \(worst) on all r1s1 traffic (\(steps) steps); allowance 1.2")
        #expect(worstRt19 <= 1.2 + 1e-6, "seed \(seed): rt19 lateral step reached \(worstRt19) x the cap")
        #expect(worst <= 1.2 + 1e-6, "seed \(seed): lateral step reached \(worst) x the cap")
    }

    @Test("T-120: on r1s1 no two traffic cars overlap and none stands still for 10 s outside a queue or a red signal in five minutes", arguments: [1, 2, 3, 4, 5, 6] as [UInt64])
    func noTrafficOverlapsOrStalls(seed: UInt64) throws {
        let graph = try loadR1S1Graph()
        var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", seed: seed, vanSeed: 9), tuning: loadTuning(), road: graph)
        var ap = AutopilotPort(road: graph)
        var still: [VehicleID: Int] = [:]
        var overlaps: [String] = []
        var stalls: Set<VehicleID> = []
        for _ in 0..<(60 * 300) {
            _ = sim.tick(ap.input(sim.state))
            let cars = sim.state.vehicles.filter { if case .traffic = $0.kind { true } else { false } }
            // A standing car is excused while a car or the player is queued in front of it, or while a red signal governs its own approach (T-120b).
            for i in cars.indices {
                for j in cars.indices where j > i && Self.overlap(cars[i], cars[j]) && overlaps.count < 5 {
                    overlaps.append("\(cars[i].id) \(cars[j].id) tick \(sim.state.tick)")
                }
                let queuing = Self.redSignalAhead(of: cars[i], sim.state, graph) || sim.state.vehicles.contains { $0.id != cars[i].id && Self.isQueuing(cars[i], behind: $0) }
                still[cars[i].id] = cars[i].speedMps < 0.3 && !queuing ? still[cars[i].id, default: 0] + 1 : 0
                if still[cars[i].id, default: 0] >= 600 { stalls.insert(cars[i].id) }
            }
            if case .ended = sim.state.phase { break }
        }
        #expect(overlaps.isEmpty, "seed \(seed): overlaps \(overlaps)")
        #expect(stalls.isEmpty, "seed \(seed): stalled \(stalls)")
    }
}
