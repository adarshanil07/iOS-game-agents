// Owner: technical-architect (contract). Do not edit; ask the architect.
import Foundation

/// The small, Equatable slice of `RunState` the HUD draws. GameWorld publishes it once per rendered frame;
/// SwiftUI only redraws when it changes. Derived by a pure function so it is unit-tested.
public struct HUDSnapshot: Hashable, Sendable {
    public var phase: RunPhase
    /// Whole mph, as shown.
    public var speedMph: Int
    public var limitMph: Int
    public var drivenSeconds: Double
    public var penaltySeconds: Double
    public var points: Int
    public var chain: Int
    public var chainMultiplier: Double
    public var boostMeter: Double
    public var routeFraction: Double
    public var camera: CameraWarning?
    public var prompts: Prompts
    public var heat: Int?
    /// Plan-view distance in whole metres (centre to centre) to the nearest traffic car ahead, or nil if none.
    /// "Ahead" = in front of the player's heading and within a corridor `max(4 m, 0.5 × forward distance)`
    /// either side. Tutorial step 3 ("a traffic car within 60 m ahead", GDD tutorial table) reads it.
    public var nearestTrafficAheadMetres: Int?
    /// The car `nearestTrafficAheadMetres` measures to, so GameWorld can ring it.
    public var nearestTrafficAhead: VehicleID?
    /// Player's gear from `VehicleDynamicsState.gear` (-1 reverse, 0 neutral, 1... forward); 0 when the player
    /// has no dynamics state (T-122 C12).
    public var gear: Int
    /// Engine speed for the rev counter, `rpm / redlineRpm` clamped to 0...1; 0 without dynamics or without a
    /// redline (T-122 C12).
    public var rpmFraction: Double
    /// Points of the drift in progress (`ScoreState.drift`), nil when not drifting (T-122 C12).
    public var driftScore: Int?

    /// - Parameter redlineRpm: the player's car redline from tuning (`cars.json` gearbox `redlineRpm`); nil keeps
    ///   `rpmFraction` at 0 (callers written before C12).
    public init(state: RunState, mphPerMps: Double, redlineRpm: Double? = nil) {
        phase = state.phase
        speedMph = Int((state.player.speedMps * mphPerMps).rounded())
        limitMph = state.route.speedLimitMph
        drivenSeconds = state.drivenSeconds
        penaltySeconds = state.penalties.reduce(0) { $0 + $1.timeSeconds }
        points = state.score.points
        chain = state.score.chain
        chainMultiplier = state.score.chainMultiplier
        boostMeter = state.score.boostMeter
        routeFraction = state.route.totalMetres > 0
            ? min(max(state.route.distanceAlongMetres / state.route.totalMetres, 0), 1) : 0
        camera = state.route.nextCamera
        prompts = state.prompts
        heat = state.pursuit?.heat
        let ahead = HUDSnapshot.nearestTrafficAhead(of: state.player, in: state.vehicles)
        nearestTrafficAhead = ahead?.id
        nearestTrafficAheadMetres = ahead.map { Int($0.distance.rounded()) }
        gear = state.player.dynamics?.gear ?? 0
        rpmFraction = HUDSnapshot.rpmFraction(rpm: state.player.dynamics?.rpm, redlineRpm: redlineRpm)
        driftScore = state.score.drift?.points
    }

    /// Pure helper behind `rpmFraction`: `rpm / redlineRpm` clamped to 0...1, 0 for missing or invalid inputs.
    public static func rpmFraction(rpm: Double?, redlineRpm: Double?) -> Double {
        guard let rpm, let redlineRpm, redlineRpm > 0, rpm.isFinite else { return 0 }
        return min(max(rpm / redlineRpm, 0), 1)
    }

    /// Pure helper behind `nearestTrafficAheadMetres`; ties go to the lower id (vehicles are sorted by id).
    public static func nearestTrafficAhead(of player: VehicleState, in vehicles: [VehicleState])
        -> (id: VehicleID, distance: Double)? {
        let forward = Vec2(-DMath.sin(player.pose.yaw), -DMath.cos(player.pose.yaw))
        let right = Vec2(-forward.y, forward.x)
        let origin = Plan.xz(player.pose.position)
        var best: (id: VehicleID, distance: Double)?
        for vehicle in vehicles {
            guard case .traffic = vehicle.kind else { continue }
            let offset = Plan.xz(vehicle.pose.position) - origin
            let along = (offset * forward).sum()
            guard along > 0, abs((offset * right).sum()) <= max(4, along * 0.5) else { continue }
            let distance = (offset * offset).sum().squareRoot()
            if let current = best, current.distance <= distance { continue }
            best = (vehicle.id, distance)
        }
        return best
    }
}
