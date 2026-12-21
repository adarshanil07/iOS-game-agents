// Owner: gameplay-engineer. Render-only tuning for vehicle visuals (T-124). Nothing here feeds back into GameCore.
enum VehicleLook {
    /// Body pitch and roll from GameCore's load transfer (radians per unit load fraction) and their limits.
    static let pitchPerLoad = 0.25
    static let rollPerLoad = 0.30
    static let maxAttitudePitch = 0.06
    static let maxAttitudeRoll = 0.08

    /// Traffic gets the full multi-part model (spinning wheels, lamps) only while it is one of the nearest
    /// `maxDetailedTraffic` cars (about 9 draws each, against 1 merged; the 150-draw budget allows two plus the
    /// player). A car is promoted within `promoteMetres` and demoted past `keepMetres`, so one at the edge never flips.
    static let maxDetailedTraffic = 2
    static let promoteMetres = 40.0
    static let keepMetres = 55.0

    /// Lamp emissive intensity: tail lamps idle dim and glow on braking, headlamps always lit.
    static let tailIdle: Float = 0.5
    static let tailBrake: Float = 4
    static let headOn: Float = 2

    /// Used when a wheel's size cannot be measured.
    static let fallbackWheelRadius: Float = 0.3
}
