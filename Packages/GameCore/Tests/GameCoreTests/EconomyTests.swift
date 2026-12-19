// Owner: gameplay-engineer (T-026). GDD 5 Coins and XP per run, medal Coins, `Economy.apply` (GDD 7).
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import GameCore

@Suite struct EconomyTests {
    let tuning: CoreTuning
    init() throws { tuning = try loadTuning() }

    func pay(_ points: Int, _ outcome: RunOutcome, fines: [Int] = []) -> (coins: Int, xp: Int) {
        let penalties = fines.map { Penalty(reason: .crash, atTick: 0, timeSeconds: 0, coinFine: $0) }
        return Economy.payout(points: points, outcome: outcome, penalties: penalties, economy: tuning.economy,
                              progression: tuning.progression)
    }

    @Test func coins_are_a_tenth_of_the_points_plus_200_for_finishing() {
        #expect(pay(1234, .finished).coins == 123 + 200)
        #expect(pay(1234, .outOfTime).coins == 123)               // points paid, no finish bonus
        #expect(pay(1234, .offence).coins == 123)
    }

    @Test func xp_is_a_tenth_of_the_points_plus_50_for_finishing() {
        #expect(pay(1234, .finished).xp == 123 + 50)
        #expect(pay(1234, .outOfTime).xp == 123)
    }

    @Test func fines_come_off_the_coins_but_never_below_zero() {
        #expect(pay(1000, .finished, fines: [100]).coins == 100 + 200 - 100)
        #expect(pay(100, .outOfTime, fines: [100, 100]).coins == 0)
        #expect(pay(1000, .finished, fines: [-500]).coins == 300)   // a negative fine is not a bonus
    }

    @Test func quitting_pays_nothing() {
        let quit = pay(9999, .quit)
        #expect(quit.coins == 0 && quit.xp == 0)
    }

    func result(medal: Medal?, seconds: Double = 150, points: Int = 3000, outcome: RunOutcome = .finished,
                ranked: Bool = false, sections: [String] = ["r1s1"]) -> RunResult {
        let setup = RunSetup(mode: .timeTrial, sections: sections.map(SectionID.init), car: "nippy", ranked: ranked, seed: 1,
                             gameClock: driveGameClock)
        let pay = Economy.payout(points: points, outcome: outcome, penalties: [], economy: tuning.economy,
                                 progression: tuning.progression)
        return RunResult(setup: setup, outcome: outcome, drivenSeconds: seconds, finalSeconds: seconds, penalties: [],
                         points: points, coinsEarned: pay.coins, xpEarned: pay.xp, medal: medal, stats: RunStats())
    }

    func apply(_ r: RunResult, to save: SaveGame) -> SaveGame {
        Economy.apply(r, to: save, economy: tuning.economy, progression: tuning.progression,
                      modeRules: tuning.modeRules)
    }

    @Test func apply_adds_coins_xp_and_the_first_time_medal_coins_cumulatively() {
        let save = SaveGame.fresh(starterCar: "nippy")
        let out = apply(result(medal: .gold), to: save)
        let m = tuning.economy.medalFirstTimeCoins
        #expect(out.coins == 500 + m.bronze + m.silver + m.gold)   // payout 300 + 200 bonus, then the three medals
        #expect(out.xp == 300 + 50)
        #expect(out.bests.first?.bestMedal == .gold)
        #expect(out.bests.first?.bestFinalSeconds == 150)
    }

    @Test func a_repeat_medal_pays_no_medal_coins_and_a_lower_best_never_replaces_a_better_one() {
        let first = apply(result(medal: .silver, seconds: 150), to: .fresh(starterCar: "nippy"))
        let again = apply(result(medal: .silver, seconds: 170), to: first)
        #expect(again.coins - first.coins == 500)                     // run payout only
        #expect(again.bests.first?.bestFinalSeconds == 150)
        let better = apply(result(medal: .gold, seconds: 140), to: again)
        #expect(better.coins - again.coins == 500 + tuning.economy.medalFirstTimeCoins.gold)
        #expect(better.bests.first?.bestFinalSeconds == 140)
        #expect(better.bests.first?.bestMedal == .gold)
        #expect(better.bests.count == 1)
    }

    @Test func bests_are_kept_per_ranked_setting() {
        let a = apply(result(medal: .bronze, ranked: false), to: .fresh(starterCar: "nippy"))
        let b = apply(result(medal: .bronze, ranked: true), to: a)
        #expect(b.bests.count == 2)
    }

    @Test func a_quit_run_and_an_out_of_time_run_change_no_best() {
        let save = SaveGame.fresh(starterCar: "nippy")
        let quit = RunResult(setup: result(medal: nil).setup, outcome: .quit, drivenSeconds: 5, finalSeconds: 5, penalties: [],
                             points: 0, coinsEarned: 0, xpEarned: 0, medal: nil, stats: RunStats())
        #expect(apply(quit, to: save) == save)
        let late = apply(result(medal: nil, seconds: 310, outcome: .outOfTime), to: save)
        #expect(late.bests.first?.bestFinalSeconds == nil)
        #expect(late.coins == 300 && late.xp == 300)
    }

    @Test func totals_stay_inside_the_save_limits() {
        var save = SaveGame.fresh(starterCar: "nippy")
        save.coins = tuning.economy.saveLimits.maxCoins - 10
        save.xp = tuning.progression.saveLimits.maxXP - 10
        let out = apply(result(medal: nil), to: save)
        #expect(out.coins == tuning.economy.saveLimits.maxCoins)
        #expect(out.xp == tuning.progression.saveLimits.maxXP)
    }

    @Test func a_full_route_run_pays_coins_but_leaves_the_section_bests_alone() {
        let out = apply(result(medal: .gold, sections: ["r1s1", "r1s2"]), to: .fresh(starterCar: "nippy"))
        #expect(out.bests.isEmpty)
        #expect(out.coins == 500)
    }

    // MARK: T-026 fix round 1 (security M1, S3; review shoulds)

    @Test func a_finished_run_below_the_physical_minimum_leaves_the_save_unchanged() {
        let minimum = tuning.modeRules.saveLimits.minPhysicalSeconds["r1s1"] ?? .nan
        let fast = result(medal: .gold, seconds: minimum - 1)
        #expect(!RunPlausibility.passes(fast, rules: tuning.modeRules))
        let save = SaveGame.fresh(starterCar: "nippy")
        #expect(apply(fast, to: save) == save)                      // no Coins, XP, best or medal
        #expect(RunPlausibility.rejects(fast, rules: tuning.modeRules))
        #expect(RunPlausibility.passes(result(medal: .gold, seconds: minimum), rules: tuning.modeRules))
    }

    @Test func the_plausibility_check_uses_driven_time_not_final_time() {
        let minimum = tuning.modeRules.saveLimits.minPhysicalSeconds["r1s1"] ?? .nan
        var r = result(medal: .gold, seconds: 150)
        r.drivenSeconds = minimum - 1                                // penalties pushed final time up
        #expect(!RunPlausibility.passes(r, rules: tuning.modeRules))
    }

    @Test func a_section_missing_from_the_minimum_table_fails_closed() {
        let r = result(medal: .gold, sections: ["zz9s9"])
        #expect(!RunPlausibility.passes(r, rules: tuning.modeRules))
        #expect(apply(r, to: .fresh(starterCar: "nippy")).bests.isEmpty)
    }

    @Test func a_non_finite_or_negative_payout_rate_fails_the_tuning_load() throws {
        var bad = tuning
        bad.economy.runPayout.coinsPerPoint = .nan
        #expect(throws: DataError.self) { try bad.validatePayoutAndScoring() }
        bad = tuning
        bad.progression.xp.xpPerPoint = -1
        #expect(throws: DataError.self) { try bad.validatePayoutAndScoring() }
        bad = tuning
        bad.scoringRules.distancePointsPerMetre = .infinity
        #expect(throws: DataError.self) { try bad.validatePayoutAndScoring() }
        try tuning.validatePayoutAndScoring()
    }

    @Test func points_to_int_conversion_never_traps() {
        #expect(Economy.safeFloor(.nan) == 0 && Economy.safeFloor(-5) == 0)
        #expect(Economy.safeFloor(.infinity) == 0 || Economy.safeFloor(.infinity) <= Int.max / 2)
        #expect(Economy.safeFloor(1e30) == Int.max / 2)
        #expect(Economy.safeFloor(12.9) == 12)
    }

    @Test func free_roam_does_not_append_an_empty_best() {
        let setup = RunSetup(mode: .freeRoam, sections: [SectionID("r1s1")], car: "nippy", ranked: false, seed: 1,
                             gameClock: driveGameClock)
        let r = RunResult(setup: setup, outcome: .offence, drivenSeconds: 100, finalSeconds: 100, penalties: [], points: 50,
                          coinsEarned: 5, xpEarned: 5, medal: nil, stats: RunStats())
        #expect(apply(r, to: .fresh(starterCar: "nippy")).bests.isEmpty)
    }

    @Test func a_full_time_trial_simulation_ends_finished_with_a_medal_that_apply_stores() throws {
        var t = try emptyRoadTuning()
        t.modeRules.medals.timeTrial["t1s1"] = .init(gold: 100, silver: 200, bronze: 300, timeCap: 400)
        t.modeRules.saveLimits.minPhysicalSeconds["t1s1"] = 1
        var sim = try runningSim(road: StraightRoad(lengthMetres: 500), tuning: t)
        sim.placePlayer(Pose(position: Vec3(0, 0, -450), yaw: 0), speedMps: 30)
        var events: [GameEvent] = []
        for _ in 0..<600 where sim.state.phase == .running { events += sim.tick(fullThrottle) }
        let r = try #require(events.compactMap { if case .ended(let r) = $0 { r } else { nil } }.first)
        #expect(r.outcome == .finished && r.medal == .gold)
        let out = Economy.apply(r, to: .fresh(starterCar: "nippy"), economy: t.economy, progression: t.progression,
                                modeRules: t.modeRules)
        #expect(out.bests.first?.bestMedal == .gold && out.bests.first?.bestFinalSeconds == r.finalSeconds)
        #expect(out.coins == r.coinsEarned + t.economy.medalFirstTimeCoins.bronze + t.economy.medalFirstTimeCoins.silver
                + t.economy.medalFirstTimeCoins.gold)
    }

    @Test func a_two_section_finish_below_the_summed_minimum_leaves_the_save_unchanged() {
        let m = tuning.modeRules.saveLimits.minPhysicalSeconds
        let sum = (m["r1s1"] ?? .nan) + (m["r1s2"] ?? .nan)
        let save = SaveGame.fresh(starterCar: "nippy")
        #expect(apply(result(medal: .gold, seconds: sum - 1, sections: ["r1s1", "r1s2"]), to: save) == save)
        #expect(apply(result(medal: .gold, seconds: sum, sections: ["r1s1", "r1s2"]), to: save).coins == 500)
    }

    @Test func a_short_offence_run_still_gets_its_payout() {
        let r = result(medal: nil, seconds: 5, points: 1000, outcome: .offence)
        #expect(!RunPlausibility.rejects(r, rules: tuning.modeRules))
        #expect(apply(r, to: .fresh(starterCar: "nippy")).coins == 100)
    }

    @Test func a_simulated_finish_below_the_minimum_has_no_medal_coins_or_xp() throws {
        var t = try emptyRoadTuning()
        t.modeRules.medals.timeTrial["t1s1"] = .init(gold: 100, silver: 200, bronze: 300, timeCap: 400)
        t.modeRules.saveLimits.minPhysicalSeconds["t1s1"] = 1000
        var sim = try runningSim(road: StraightRoad(lengthMetres: 500), tuning: t)
        sim.placePlayer(Pose(position: Vec3(0, 0, -450), yaw: 0), speedMps: 30)
        var events: [GameEvent] = []
        for _ in 0..<600 where sim.state.phase == .running { events += sim.tick(fullThrottle) }
        let r = try #require(events.compactMap { if case .ended(let r) = $0 { r } else { nil } }.first)
        #expect(r.outcome == .finished && r.medal == nil && r.coinsEarned == 0 && r.xpEarned == 0)
    }

    @Test func a_time_trial_section_without_a_minimum_fails_the_tuning_load() {
        var bad = tuning
        bad.modeRules.saveLimits.minPhysicalSeconds["r1s1"] = nil
        #expect(throws: DataError.self) { try bad.validatePayoutAndScoring() }
    }

    @Test func a_zero_time_or_final_below_driven_time_fails_plausibility() {
        var r = result(medal: .gold, seconds: 150)
        r.finalSeconds = 100
        #expect(!RunPlausibility.passes(r, rules: tuning.modeRules))
        r = result(medal: .gold, seconds: 0)
        #expect(!RunPlausibility.passes(r, rules: tuning.modeRules))
    }
}
