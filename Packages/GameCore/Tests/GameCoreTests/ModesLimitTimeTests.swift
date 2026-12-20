// Owner: gameplay-engineer (T-026). Clean Licence limit time and medals (GDD 5, T-037 review).
import Foundation
import Testing
import CoreContracts
import RoadNetwork
@testable import GameCore

@Suite struct ModesLimitTimeTests {
    let rules: ModeRules.CleanLicenceMedals
    init() throws { rules = try loadTuning().modeRules.medals.cleanLicence }

    @Test func the_r1s1_limit_time_is_the_unrounded_242_6_seconds() throws {
        let graph = try loadR1S1Graph()
        let t = try #require(RouteLimitTime.seconds(roads: graph.sections.flatMap(\.roads), mphToMps: 0.44704))
        #expect(abs(t - 242.6) < 0.1)
        let sim = try Simulation(setup: driveSetup(mode: .cleanLicence, section: "r1s1"), tuning: loadTuning(), road: graph)
        #expect(sim.limitTimeSeconds == t)
    }

    @Test func clean_licence_limits_come_from_242_6_not_the_rounded_243() {
        // 1.10 x 242.6 = 266.86 s (gold); 1.10 x 243 = 267.3 s would wrongly make 267.1 gold.
        #expect(Medals.cleanLicence(finalSeconds: 266.8, limitTimeSeconds: 242.6, rules: rules) == .gold)
        #expect(Medals.cleanLicence(finalSeconds: 267.1, limitTimeSeconds: 242.6, rules: rules) == .silver)
        // 1.25 x 242.6 = 303.25 s (silver); 303.5 is bronze (243 x 1.25 = 303.75 would be silver).
        #expect(Medals.cleanLicence(finalSeconds: 303.2, limitTimeSeconds: 242.6, rules: rules) == .silver)
        #expect(Medals.cleanLicence(finalSeconds: 303.5, limitTimeSeconds: 242.6, rules: rules) == .bronze)
        #expect(Medals.cleanLicence(finalSeconds: 100, limitTimeSeconds: nil, rules: rules) == .bronze)
    }

    @Test func time_trial_medals_follow_the_modes_json_times() throws {
        let t = try #require(loadTuning().modeRules.medals.timeTrial["r1s1"])
        #expect(Medals.timeTrial(finalSeconds: t.gold, thresholds: t) == .gold)
        #expect(Medals.timeTrial(finalSeconds: t.gold + 0.01, thresholds: t) == .silver)
        #expect(Medals.timeTrial(finalSeconds: t.silver + 0.01, thresholds: t) == .bronze)
        #expect(Medals.timeTrial(finalSeconds: t.bronze + 0.01, thresholds: t) == nil)
    }

    @Test func r1s1_medal_times_rise_gold_silver_bronze_cap() throws {
        let t = try #require(loadTuning().modeRules.medals.timeTrial["r1s1"])
        #expect(t.gold < t.silver && t.silver < t.bronze && t.bronze < t.timeCap)
    }

    @Test func r1s1_time_trial_is_a_pace_mode_gold_beats_the_legal_time_and_a_gold_run_is_plausible() throws {
        let tuning = try loadTuning()
        let t = try #require(tuning.modeRules.medals.timeTrial["r1s1"])
        let graph = try loadR1S1Graph()
        let limit = try #require(RouteLimitTime.seconds(roads: graph.sections.flatMap(\.roads), mphToMps: 0.44704))
        // D-46: Time Trial is a pace mode; gold needs speeding between cameras, so gold beats the legal time
        // but stays above the physical minimum for the section.
        #expect(t.gold < limit)
        let minPhysical = try #require(tuning.modeRules.saveLimits.minPhysicalSeconds["r1s1"])
        #expect(t.gold > minPhysical)
        #expect(t.gold == 165 && t.silver == 185 && t.bronze == 215 && t.timeCap == 320)
        let pen = tuning.scoring.penalties
        #expect(pen.crashTimePenaltySeconds == 5 && pen.wreckTimePenaltySeconds == 8)
        let setup = RunSetup(mode: .timeTrial, sections: [SectionID("r1s1")], car: "nippy", ranked: false, seed: 1,
                             gameClock: driveGameClock)
        let run = RunResult(setup: setup, outcome: .finished, drivenSeconds: t.gold, finalSeconds: t.gold, penalties: [],
                            points: 0, coinsEarned: 0, xpEarned: 0, medal: .gold, stats: RunStats())
        #expect(RunPlausibility.passes(run, rules: tuning.modeRules))
        #expect(!RunPlausibility.rejects(run, rules: tuning.modeRules))
    }

    @Test func shake_the_tail_medals_follow_the_score_thresholds() throws {
        let s = try loadTuning().modeRules.medals.shakeTheTailScore
        #expect(Medals.shakeTheTail(points: s.gold, rules: s) == .gold)
        #expect(Medals.shakeTheTail(points: s.silver, rules: s) == .silver)
        #expect(Medals.shakeTheTail(points: s.bronze - 1, rules: s) == nil)
    }
}
