// Owner: gameplay-engineer (T-026). GDD 5 and 7: what a run pays and how a result changes the save.
import CoreContracts

public enum Economy {
    /// Coins = floor(points x coinsPerPoint) + finish bonus (only if finished) - fines, never below 0.
    /// XP = floor(points x xpPerPoint) + finishing XP (only if finished). Quitting pays nothing.
    public static func payout(points: Int, outcome: RunOutcome, penalties: [Penalty],
                              economy: EconomyTuning, progression: ProgressionTuning) -> (coins: Int, xp: Int) {
        guard outcome != .quit else { return (0, 0) }
        let finished = outcome == .finished || outcome == .madeIt
        let earned = Double(max(0, points))
        var coins = safeFloor(earned * economy.runPayout.coinsPerPoint)
        var xp = safeFloor(earned * progression.xp.xpPerPoint)
        if finished {
            coins += economy.runPayout.finishCoinBonus
            xp += progression.xp.xpForFinishingSection
        }
        let fines = penalties.reduce(0) { $0 + max(0, $1.coinFine) }
        return (max(0, coins - fines), xp)
    }

    /// Floor to Int that cannot trap: NaN, infinity and negatives become 0, huge values clamp to Int.max / 2.
    static func safeFloor(_ value: Double) -> Int {
        let v = value + 1e-9
        guard v.isFinite, v > 0 else { return 0 }
        return v >= Double(Int.max / 2) ? Int.max / 2 : Int(v.rounded(.down))
    }

    /// First-time medal Coins: every tier above the best medal already held, up to `medal` (cumulative).
    public static func medalCoins(new medal: Medal?, held: Medal?, economy: EconomyTuning) -> Int {
        guard let medal else { return 0 }
        var total = 0
        for tier in Medal.allCases where tier <= medal && (held.map { tier > $0 } ?? true) {
            switch tier {
            case .bronze: total += economy.medalFirstTimeCoins.bronze
            case .silver: total += economy.medalFirstTimeCoins.silver
            case .gold: total += economy.medalFirstTimeCoins.gold
            }
        }
        return total
    }

    /// Applies a finished run to the save: Coins and XP (with first-time medal Coins), personal bests, best medal.
    /// Quit runs change nothing. Totals stay within `0...maxCoins` and `0...maxXP`. Multi-section (full-route)
    /// runs update Coins and XP but not the per-section bests. A finish shorter than the physical minimum of its
    /// sections (`RunPlausibility`) is rejected: the save is returned unchanged. Short caught, offence and
    /// out-of-time runs still pay, but set no best and no medal.
    /// `SectionBest.bestPoints` is display only and must never feed a leaderboard (SECURITY.md).
    public static func apply(_ result: RunResult, to save: SaveGame, economy: EconomyTuning,
                             progression: ProgressionTuning, modeRules: ModeRules) -> SaveGame {
        guard result.outcome != .quit, !RunPlausibility.rejects(result, rules: modeRules) else { return save }
        var out = save
        var coins = result.coinsEarned
        if result.setup.sections.count == 1, RunPlausibility.passes(result, rules: modeRules), let section = result.setup.sections.first {
            let mode = result.setup.mode, ranked = result.setup.ranked
            let index = out.bests.firstIndex { $0.section == section && $0.mode == mode && $0.ranked == ranked }
            var best = index.map { out.bests[$0] }
                ?? SectionBest(section: section, mode: mode, ranked: ranked, bestFinalSeconds: nil, bestPoints: nil,
                               bestMedal: nil, ghostFile: nil)
            coins += medalCoins(new: result.medal, held: best.bestMedal, economy: economy)
            if let medal = result.medal, medal > (best.bestMedal ?? .bronze) || best.bestMedal == nil { best.bestMedal = medal }
            if mode == .timeTrial, result.outcome == .finished, result.finalSeconds.isFinite {
                best.bestFinalSeconds = min(best.bestFinalSeconds ?? .infinity, result.finalSeconds)
            }
            if mode != .timeTrial, mode != .freeRoam { best.bestPoints = max(best.bestPoints ?? 0, result.points) }
            let empty = best.bestFinalSeconds == nil && best.bestPoints == nil && best.bestMedal == nil
            if let index { out.bests[index] = best } else if !empty {
                out.bests.append(best)
                out.bests.sort { ($0.section.rawValue, $0.mode.rawValue, $0.ranked ? 1 : 0) < ($1.section.rawValue, $1.mode.rawValue, $1.ranked ? 1 : 0) }
            }
        }
        out.coins = min(economy.saveLimits.maxCoins, max(0, out.coins + coins))
        out.xp = min(progression.saveLimits.maxXP, max(0, out.xp + result.xpEarned))
        return out
    }
}
