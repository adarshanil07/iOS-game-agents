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
