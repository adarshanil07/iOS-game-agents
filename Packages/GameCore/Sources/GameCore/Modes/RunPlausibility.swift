// Owner: gameplay-engineer (T-026). The one plausibility check for a finished run (docs/reports/T-026-security-compliance.md M1).
// Economy.apply uses it before a time becomes a best or a medal is stored; the leaderboard submit must use it too.
import CoreContracts

public enum RunPlausibility {
    /// True when the run's driven time is finite and at least the physical minimum for its section
    /// (`modes.json: saveLimits.minPhysicalSeconds`). Uses driven time, not final time, so time penalties cannot
    /// make an impossibly short drive pass. A section missing from the table fails closed.
    public static func passes(_ result: RunResult, rules: ModeRules) -> Bool {
        guard result.drivenSeconds.isFinite, result.drivenSeconds > 0, result.finalSeconds.isFinite,
              result.finalSeconds >= result.drivenSeconds, !result.setup.sections.isEmpty else { return false }
        var minimum = 0.0
        for section in result.setup.sections {
            guard let seconds = rules.saveLimits.minPhysicalSeconds[section.rawValue], seconds.isFinite, seconds > 0 else { return false }
            minimum += seconds
        }
        return result.drivenSeconds >= minimum
    }

    /// True when the run claims a finish (`.finished` or `.madeIt`) but fails `passes`. Such a run earns no medal,
    /// Coins or XP and changes no save. Short `.caught`, `.offence` and `.outOfTime` runs are honest and are not rejected.
    public static func rejects(_ result: RunResult, rules: ModeRules) -> Bool {
        (result.outcome == .finished || result.outcome == .madeIt) && !passes(result, rules: rules)
    }
}
