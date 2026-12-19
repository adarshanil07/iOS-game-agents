// Owner: technical-architect (contract). Do not edit; ask the architect.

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

    public init(state: RunState, mphPerMps: Double) {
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
    }
}
