// Owner: gameplay-engineer (T-103). GDD 12.1.2 R-DRV-M2-9 / D-53: points for a held slide. Thresholds for what counts as a
// drift live in the dynamics (`cars.json: handling.drift`); this file only scores `VehicleDynamicsState.isDrifting`.
import CoreContracts

/// Scoring numbers for drifts. From `scoring.json: driftM2` (GDD 12.5.1).
public struct DriftRules: Decodable, Sendable, Equatable {
    /// Points per second at the reference angle and speed (before the chain multiplier).
    public var pointsPerSecond: Double
    public var referenceAngleDeg: Double
    public var angleFactorMin: Double
    public var angleFactorMax: Double
    public var referenceSpeedMps: Double
    public var speedFactorMax: Double
    /// A drift shorter than this banks nothing (a twitch is not a drift).
    public var minSeconds: Double
    /// Rear slip beyond this is a spin: the drift is lost.
    public var spinLimitDeg: Double

    /// After a drift is lost (contact, reset, spin) a new one cannot start for this long, so a spin that keeps
    /// `isDrifting` on does not restart at once. The GDD gives none; this is an engine guard, not a balance number.
    public static let lostLockoutSeconds = 0.5
}

/// The drift being scored. Unrounded; `ScoreState.drift` carries the floor.
struct DriftTrack: Sendable {
    var rawPoints = 0.0
    var seconds = 0.0
    var distanceMetres = 0.0
    var peakAngle = 0.0

    func score(points: Int) -> DriftScore {
        DriftScore(points: points, seconds: seconds, distanceMetres: distanceMetres, peakAngleRadians: peakAngle)
    }
}

extension Simulation {
    /// One tick of drift scoring. `lostThisTick`: a contact or reset happened. Banks at once when the slide ends cleanly.
    mutating func stepDrift(lostThisTick: Bool, events: inout [GameEvent]) {
        let rules = tuning.scoringRules.drift
        let dyn = state.player.dynamics
        let slip = dyn.map { $0.slipAngleRear.isFinite ? abs($0.slipAngleRear) : 0 } ?? 0
        let active = dyn?.isDrifting ?? false
        let spun = slip > rules.spinLimitDeg * DMath.pi / 180
        scorer.driftLockoutSeconds = max(0, scorer.driftLockoutSeconds - tickRate.dt)
        if scorer.drift != nil {
            if lostThisTick || spun { closeDrift(.lost, events: &events); return }
            if !active { closeDrift(.banked, events: &events); return }
        } else if active, !lostThisTick, !spun, scorer.driftLockoutSeconds <= 0 {
            scorer.drift = DriftTrack()
            events.append(.driftStarted)
        }
        guard var track = scorer.drift else { return }
        let dt = tickRate.dt
        let speed = max(0, state.player.speedMps)
        let angleFactor = min(rules.angleFactorMax, max(rules.angleFactorMin, slip / (rules.referenceAngleDeg * DMath.pi / 180)))
        let speedFactor = min(rules.speedFactorMax, speed / rules.referenceSpeedMps)
        track.rawPoints += rules.pointsPerSecond * angleFactor * speedFactor * max(1, state.score.chainMultiplier) * dt
        track.seconds += dt
        track.distanceMetres += speed * dt
        track.peakAngle = max(track.peakAngle, slip)
        scorer.drift = track
        state.score.drift = track.score(points: Economy.safeFloor(track.rawPoints))
    }

    /// Ends the drift in progress; a banked drift adds its points to the run score (never for a spin or a twitch).
    mutating func closeDrift(_ outcome: GameEvent.DriftEnd.Outcome, events: inout [GameEvent]) {
        guard let track = scorer.drift else { return }
        let worth = track.seconds >= tuning.scoringRules.drift.minSeconds ? Economy.safeFloor(track.rawPoints) : 0
        if outcome == .banked { scorer.total += Double(worth); updatePoints() }
        events.append(.driftEnded(.init(outcome: outcome, score: track.score(points: worth))))
        if outcome == .lost { scorer.driftLockoutSeconds = DriftRules.lostLockoutSeconds }
        scorer.drift = nil
        state.score.drift = nil
    }
}
