// Owner: gameplay-engineer (T-046). modes.json seeds.trafficSeedBySection (fixed Time Trial traffic seed per section).
import Foundation
import Testing
import CoreContracts
@testable import GameCore

@Suite struct TrafficSeedTuningTests {
    static let directory = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().appending(path: "data/tuning")

    /// The real tuning files with `modes.json: seeds.trafficSeedBySection` edited by `edit` (a fixture; the file on disk is untouched).
    func load(_ edit: (inout [String: Any]) -> Void) throws -> CoreTuning {
        let names = try FileManager.default.contentsOfDirectory(atPath: Self.directory.path(percentEncoded: false))
            .filter { $0.hasSuffix(".json") }
        var files: [String: Data] = [:]
        for name in names { files[name] = try Data(contentsOf: Self.directory.appending(path: name)) }
        let modes = try #require(files["modes.json"])
        var json = try #require(JSONSerialization.jsonObject(with: modes) as? [String: Any])
        var seeds = try #require(json["seeds"] as? [String: Any])
        var map = try #require(seeds["trafficSeedBySection"] as? [String: Any])
        edit(&map)
        seeds["trafficSeedBySection"] = map
        json["seeds"] = seeds
        files["modes.json"] = try JSONSerialization.data(withJSONObject: json)
        return try CoreTuning.load(TuningLoader(source: .inMemory(files)))
    }

    @Test func the_shipped_modes_json_loads_and_r1s1_has_seed_1406001() throws {
        let t = try loadTuning()
        #expect(t.modeRules.trafficSeed(forSection: "r1s1") == 1_406_001)
        for section in t.modeRules.medals.timeTrial.keys { #expect(t.modeRules.trafficSeed(forSection: section) != nil) }
        #expect(t.modeRules.trafficSeed(forSection: "nowhere") == nil)
    }

    @Test func a_fixture_that_changes_a_seed_loads_and_returns_it() throws {
        let t = try load { $0["r1s1"] = 7 }
        #expect(t.modeRules.trafficSeed(forSection: "r1s1") == 7)
    }

    @Test func a_missing_seed_for_a_time_trial_section_fails_the_load() {
        #expect(throws: DataError.self) { try load { $0["r1s1"] = nil } }
    }

    @Test func a_negative_seed_fails_the_load() {
        #expect(throws: DataError.self) { try load { $0["r1s1"] = -1 } }
    }

    @Test func a_non_integer_seed_fails_the_load() {
        #expect(throws: (any Error).self) { try load { $0["r1s1"] = 1.5 } }
        #expect(throws: (any Error).self) { try load { $0["r1s1"] = "1406001" } }
    }

    @Test func the_tuning_validation_alone_rejects_a_missing_and_a_negative_seed() throws {
        var t = try loadTuning()
        t.modeRules.seeds?.trafficSeedBySection?["r1s1"] = nil
        #expect(throws: DataError.self) { try t.validatePayoutAndScoring() }
        t.modeRules.seeds = nil
        #expect(throws: DataError.self) { try t.validatePayoutAndScoring() }
    }
}
