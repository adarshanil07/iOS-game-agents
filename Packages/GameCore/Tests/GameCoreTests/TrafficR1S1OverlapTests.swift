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
            // A standing car is excused while a car or the player is queued in front of it, or while any signal is red (T-120b).
            let someSignalRed = sim.state.signals.contains { $0.aspect == .red || $0.aspect == .redAmber }
            for i in cars.indices {
                for j in cars.indices where j > i && Self.overlap(cars[i], cars[j]) && overlaps.count < 5 {
                    overlaps.append("\(cars[i].id) \(cars[j].id) tick \(sim.state.tick)")
                }
                let queuing = someSignalRed || sim.state.vehicles.contains { $0.id != cars[i].id && Self.isQueuing(cars[i], behind: $0) }
                still[cars[i].id] = cars[i].speedMps < 0.3 && !queuing ? still[cars[i].id, default: 0] + 1 : 0
                if still[cars[i].id, default: 0] >= 600 { stalls.insert(cars[i].id) }
            }
            if case .ended = sim.state.phase { break }
        }
        #expect(overlaps.isEmpty, "seed \(seed): overlaps \(overlaps)")
        #expect(stalls.isEmpty, "seed \(seed): stalled \(stalls)")
    }
}
