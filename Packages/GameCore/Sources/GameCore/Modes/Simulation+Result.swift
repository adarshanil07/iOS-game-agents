// Owner: gameplay-engineer (T-026). Builds the `RunResult` for any ending (GDD 4.8, 5).
import CoreContracts

extension Simulation {
    /// Time Trial medal limits and cap for the run's sections, summed in route order. Nil unless every section
    /// has an entry in `modes.json: medals.timeTrial` (a section without one has no cap and no medal).
    static func timeTrialThresholds(for sections: [SectionID], rules: ModeRules) -> ModeRules.TimeTrialMedals? {
        guard !sections.isEmpty else { return nil }
        var sum = ModeRules.TimeTrialMedals(gold: 0, silver: 0, bronze: 0, timeCap: 0)
        for section in sections {
            guard let t = rules.medals.timeTrial[section.rawValue] else { return nil }
            sum.gold += t.gold; sum.silver += t.silver; sum.bronze += t.bronze; sum.timeCap += t.timeCap
        }
        return sum
    }

    func makeResult(_ outcome: RunOutcome) -> RunResult {
        let penaltySeconds = state.penalties.reduce(0) { $0 + max(0, $1.timeSeconds) }
        let final = state.drivenSeconds + penaltySeconds
        let points = outcome == .quit ? 0 : state.score.points
        let pay = Economy.payout(points: points, outcome: outcome, penalties: state.penalties,
                                 economy: tuning.economy, progression: tuning.progression)
        let result = RunResult(setup: state.setup, outcome: outcome, drivenSeconds: state.drivenSeconds, finalSeconds: final,
                               penalties: state.penalties, points: points, coinsEarned: pay.coins, xpEarned: pay.xp,
                               medal: medal(for: outcome, points: points, finalSeconds: final), stats: stats)
        guard RunPlausibility.rejects(result, rules: tuning.modeRules) else { return result }
        var rejected = result                       // an impossible finish shows and pays nothing (security M1)
        rejected.medal = nil; rejected.coinsEarned = 0; rejected.xpEarned = 0
        return rejected
    }

    private func medal(for outcome: RunOutcome, points: Int, finalSeconds: Double) -> Medal? {
        switch (state.setup.mode, outcome) {
        case (.timeTrial, .finished):
            return medalThresholds.flatMap { Medals.timeTrial(finalSeconds: finalSeconds, thresholds: $0) }
        case (.shakeTheTail, .quit), (.shakeTheTail, .offence):
            return nil
        case (.shakeTheTail, _):
            return Medals.shakeTheTail(points: points, rules: tuning.modeRules.medals.shakeTheTailScore)
        case (.cleanLicence, .finished):
            return Medals.cleanLicence(finalSeconds: finalSeconds, limitTimeSeconds: limitTimeSeconds,
                                       rules: tuning.modeRules.medals.cleanLicence)
        default:
            return nil
        }
    }
}
