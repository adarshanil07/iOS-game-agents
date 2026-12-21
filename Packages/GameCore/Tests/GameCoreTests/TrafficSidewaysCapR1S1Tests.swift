// Owner: qa-engineer (T-098b). The T-098 acceptance the engineer could not place: RoadNetwork's mitred lane lines mean the
// TrafficAI sideways safety cap never has to move a car on the shipped route.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
import TrafficAI
@testable import GameCore

@Suite struct TrafficSidewaysCapR1S1Tests {
    @Test("T-098: on r1s1 the sideways cap never changes a traffic car's pose in five minutes (mitred lane lines)", arguments: [1, 2, 3] as [UInt64])
    func sidewaysCapNeverFiresOnR1S1(seed: UInt64) throws {
        let graph = try loadR1S1Graph()
        let tuning = try loadTuning()
        let probe = SidewaysCapProbe()
        try SidewaysCapProbe.$current.withValue(probe) {
            var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", seed: seed, vanSeed: 9), tuning: tuning, road: graph)
            var ap = AutopilotPort(road: graph)
            for _ in 0..<(60 * 300) {
                _ = sim.tick(ap.input(sim.state))
                if case .ended = sim.state.phase { break }
            }
        }
        #expect(probe.count == 0, "seed \(seed): the cap fired \(probe.count) times")
    }
}
