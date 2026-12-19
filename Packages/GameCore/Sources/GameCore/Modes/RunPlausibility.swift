// Owner: gameplay-engineer (T-026). The one plausibility check for a finished run (docs/reports/T-026-security-compliance.md M1).
// Economy.apply uses it before a time becomes a best or a medal is stored; the leaderboard submit must use it too.
import CoreContracts

public enum RunPlausibility {
    /// True when the run's driven time is finite and at least the physical minimum for its section
    /// (`modes.json: saveLimits.minPhysicalSeconds`). Uses driven time, not final time, so time penalties cannot
    /// make an impossibly short drive pass. A section missing from the table fails closed.
    public static func passes(_ result: RunResult, rules: ModeRules) -> Bool {
        guard result.drivenSeconds.isFinite, !result.setup.sections.isEmpty else { return false }
        var minimum = 0.0
        for section in result.setup.sections {
            guard let seconds = rules.saveLimits.minPhysicalSeconds[section.rawValue], seconds.isFinite else { return false }
            minimum += seconds
        }
        return result.drivenSeconds >= minimum
    }
}
