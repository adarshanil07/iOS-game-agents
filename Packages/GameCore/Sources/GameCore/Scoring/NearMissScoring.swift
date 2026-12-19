// Owner: gameplay-engineer (T-026). GDD 4.4 R-NM-2 and R-NM-3: the near-miss points formula, as pure functions.
import CoreContracts

public enum NearMissScoring {
    /// Chain multiplier: 1 + step x (chain - 1), capped (R-NM-3). `chain` 0 or 1 gives 1.
    public static func multiplier(chain: Int, rules: ScoringRules.ChainRules) -> Double {
        guard chain > 1 else { return 1 }
        return min(rules.multiplierMax, 1 + rules.multiplierStep * Double(chain - 1))
    }

    /// Closeness factor: linear from `closenessFactorAtMaxGap` at `maxGapMetres` to `closenessFactorAtMinGap`
    /// at `minGapMetres`, clamped.
    public static func closeness(gapMetres: Double, rules r: ScoringRules.NearMissRules) -> Double {
        let span = r.maxGapMetres - r.minGapMetres
        guard span > 0 else { return r.closenessFactorAtMinGap }
        let t = min(1, max(0, (r.maxGapMetres - gapMetres) / span))
        return r.closenessFactorAtMaxGap + (r.closenessFactorAtMinGap - r.closenessFactorAtMaxGap) * t
    }

    /// Type multiplier: police cars, buses and lorries pay more.
    public static func typeFactor(_ kind: VehicleKind, rules r: ScoringRules.NearMissRules) -> Double {
        switch kind {
        case .police: r.policeCarMultiplier
        case .traffic(let type): (type == "bus" || type == "lorry") ? r.busOrLorryMultiplier : 1
        case .player, .helicopter: 1
        }
    }

    /// Points for one near miss, rounded down (R-NM-2). `chainMultiplier` already includes this near miss.
    public static func points(gapMetres: Double, playerSpeedMps: Double, kind: VehicleKind,
                              chainMultiplier: Double, rules: ScoringRules) -> Int {
        let r = rules.nearMiss
        let speed = min(r.speedFactorMax, max(1, playerSpeedMps / r.speedFactorReferenceMps))
        let raw = r.basePoints * closeness(gapMetres: gapMetres, rules: r) * speed * typeFactor(kind, rules: r) * chainMultiplier
        return Int((raw + 1e-9).rounded(.down))      // the epsilon keeps exact products such as 225 from floor-ing to 224
    }
}
