// Owner: gameplay-engineer (T-026). GDD 5 medals, from `modes.json: medals`.
import CoreContracts

public enum Medals {
    /// Time Trial: final time at or under a threshold. Nil when slower than bronze.
    public static func timeTrial(finalSeconds: Double, thresholds t: ModeRules.TimeTrialMedals) -> Medal? {
        if finalSeconds <= t.gold { return .gold }
        if finalSeconds <= t.silver { return .silver }
        if finalSeconds <= t.bronze { return .bronze }
        return nil
    }

    /// Shake the Tail: points at or over a threshold.
    public static func shakeTheTail(points: Int, rules: ModeRules.ShakeTheTailScore) -> Medal? {
        if points >= rules.gold { return .gold }
        if points >= rules.silver { return .silver }
        if points >= rules.bronze { return .bronze }
        return nil
    }

    /// Clean Licence for a clean finish: bronze, silver within `silverMax` x limit time, gold within `goldMax`.
    /// `limitTimeSeconds` is the unrounded time to drive the section at exactly each posted limit (242.6 s on
    /// r1s1, not the rounded 243 shown in level data). Nil limit time: bronze only.
    public static func cleanLicence(finalSeconds: Double, limitTimeSeconds: Double?, rules: ModeRules.CleanLicenceMedals) -> Medal {
        guard let limit = limitTimeSeconds else { return .bronze }
        if finalSeconds <= limit * rules.goldMaxTimeFactorOfLimitTime { return .gold }
        if finalSeconds <= limit * rules.silverMaxTimeFactorOfLimitTime { return .silver }
        return .bronze
    }
}
