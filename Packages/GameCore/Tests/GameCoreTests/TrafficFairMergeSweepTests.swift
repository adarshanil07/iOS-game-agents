// Owner: gameplay-engineer (T-120). How the dead-lane spawn fraction (data/tuning/traffic.json flowM2.deadLaneSpawnFraction) moves
// the longest hold at the rt14 to rt15 lane drop. Only the shipped 0.5 is bounded; 0.25 and 0.75 are printed for the record.
import Foundation
import Testing
@testable import GameCore

@Suite struct TrafficFairMergeSweepTests {
    static let seeds: [UInt64] = [1_406_001, 1_406_002, 1_406_003, 777, 4242, 90210, 31337, 555, 9822, 12288, 12973, 11_329, 13_795]
    /// 0.25 and 0.75 are only recorded, so five seeds are enough for them (T-120b); the asserted 0.5 keeps all of them.
    static let recordSeeds: [UInt64] = [1_406_001, 777, 4242, 9822, 13_795]

    @Test("T-120/D-P21: at fraction 0.5 every fair-merge seed holds at most 4.5 s; 0.25 and 0.75 are measured and printed")
    func maxHoldAtThreeFractions() throws {
        let merge = TrafficFairMergeTests()
        for fraction in [0.25, 0.5, 0.75] {
            var worst = 0.0
            var worstSeed: UInt64 = 0
            var hardSeeds: [UInt64] = []
            for traffic in (fraction == 0.5 ? Self.seeds : Self.recordSeeds) {
                var stall = 0.0
                var hard: [String] = []
                _ = try merge.carefulContacts(van: 11, traffic: traffic, startLane: 0, deadLaneFraction: fraction, stallSeconds: &stall, hard: &hard)
                if stall > worst { worst = stall; worstSeed = traffic }
                if !hard.isEmpty { hardSeeds.append(traffic) }
            }
            print("T-120 deadLaneSpawnFraction \(fraction): max hold \(worst) s (seed \(worstSeed)), seeds with a hard contact \(hardSeeds)")
            if fraction == 0.5 {
                #expect(worst <= 4.5, "fraction 0.5: held \(worst) s on seed \(worstSeed)")
            }
        }
    }
}
