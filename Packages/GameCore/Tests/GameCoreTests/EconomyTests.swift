// Owner: gameplay-engineer (T-026). GDD 5 Coins and XP per run, medal Coins, `Economy.apply` (GDD 7).
import Foundation
import Testing
import CoreContracts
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
        Economy.apply(r, to: save, economy: tuning.economy, progression: tuning.progression)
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
}
