// Owner: gameplay-engineer (T-026). GDD 4.4, 4.5: the bookkeeping the points rules need between ticks.
import CoreContracts

/// Per-run scoring memory. The visible numbers live in `RunState.score`; this holds what the rules need on top.
struct ScoreKeeper: Sendable {
    /// One vehicle the player is currently alongside (longitudinal overlap), with the closest approach so far.
    struct Pass: Sendable {
        var minGap: Double
        var speedAtMinGap: Double
        var contacted: Bool
        var lastSeenTick: UInt64
    }

    /// Exact points so far; `ScoreState.points` is its floor (distance and speed points are fractional).
    var total: Double = 0
    /// Furthest route distance already paid for (reversing and re-driving a stretch earns nothing twice).
    var furthestMetres: Double?
    /// Route distance at the previous tick, for clean-stretch progress.
    var previousMetres: Double?
    var speedBonusActive = false
    var passes: [VehicleID: Pass] = [:]
    /// The drift in progress, unrounded (T-103). `ScoreState.drift` shows its floor.
    var drift: DriftTrack?
    /// Seconds left before a new drift may start after a lost one.
    var driftLockoutSeconds = 0.0
    /// Wheels that were on a kerb last tick (bit per `KerbStrike.Wheel` case order), to spot the tick of a strike.
    var kerbWheelMask: UInt8 = 0

    mutating func rebase(to metres: Double) {
        previousMetres = metres
        passes.removeAll(keepingCapacity: true)
    }
}
