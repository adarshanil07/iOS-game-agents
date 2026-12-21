import Foundation
import Testing
@testable import GameCore
@Suite struct ZZDebug {
    @Test func dbg() throws {
        var lines: [String] = []
        for seed in [UInt64(1_406_001), 1_406_002, 1_406_003, 777, 4242, 90210, 31337, 555, 9822, 12288, 12973, 11_329, 13_795] {
            var stall = 0.0
            var hard: [String] = []
            let c = try TrafficFairMergeTests().carefulContacts(van: 11, traffic: seed, startLane: 0, stallSeconds: &stall, hard: &hard)
            lines.append("HOLD \(seed) \(String(format: "%.2f", stall)) contacts \(c.count) hard \(hard.count)")
        }
        Issue.record("\(lines.joined(separator: "\n"))")
    }
}
