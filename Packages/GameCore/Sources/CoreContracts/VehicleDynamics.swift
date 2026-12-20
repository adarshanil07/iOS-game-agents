// Owner: technical-architect (contract, T-093 C2). Do not edit; ask the architect.

/// Physics detail of a car driven by the dynamic model (M2 single-track model, ARCHITECTURE 5.3). Set on the
/// player (and later police); nil on traffic, which stays kinematic. Nil values are omitted from the JSON, so
/// digests of states without dynamics are unchanged.
///
/// Readers: GameWorld (body pitch/roll, wheel spin, tyre smoke, skid marks), GameServices feel (skid audio,
/// haptics), GameUI HUD (gear, rev counter). Only GameCore writes it.
///
/// Sign conventions (see `Geometry.swift`): car frame x = right, forward = along the heading; yaw grows to the
/// left (counter-clockwise seen from above).
public struct VehicleDynamicsState: Hashable, Codable, Sendable {
    /// Velocity of the centre of gravity along the car's heading, m/s (negative when reversing).
    public var forwardMps: Double
    /// Velocity of the centre of gravity across the car, m/s, positive = sliding to the car's right.
    public var lateralMps: Double
    /// Yaw rate, rad/s, positive = turning left (yaw increasing).
    public var yawRate: Double
    /// Front and rear axle slip angles, radians: angle between where the axle points and where it is moving,
    /// positive when the axle slides to the car's right. |rear| > |front| with the same sign = oversteer.
    public var slipAngleFront: Double
    public var slipAngleRear: Double
    /// Filtered load transfer as a fraction of the car's weight: longitudinal positive = weight moved to the
    /// front (braking), lateral positive = weight moved to the right side (turning left). Drives pitch and roll.
    public var loadTransferLongitudinal: Double
    public var loadTransferLateral: Double
    /// Driven-wheel slip ratio: 0 = rolling, > 0 = wheelspin, < 0 = locking under braking.
    public var wheelSpin: Double
    /// -1 = reverse, 0 = neutral, 1... = forward gears.
    public var gear: Int
    public var rpm: Double
    /// What each axle is on.
    public var surfaceFront: RoadSurfaceKind
    public var surfaceRear: RoadSurfaceKind
    /// True while GameCore counts the car as drifting (rules in GameCore, thresholds in tuning).
    public var isDrifting: Bool

    public init(forwardMps: Double, lateralMps: Double, yawRate: Double, slipAngleFront: Double, slipAngleRear: Double,
                loadTransferLongitudinal: Double, loadTransferLateral: Double, wheelSpin: Double, gear: Int, rpm: Double,
                surfaceFront: RoadSurfaceKind, surfaceRear: RoadSurfaceKind, isDrifting: Bool) {
        self.forwardMps = forwardMps; self.lateralMps = lateralMps; self.yawRate = yawRate
        self.slipAngleFront = slipAngleFront; self.slipAngleRear = slipAngleRear
        self.loadTransferLongitudinal = loadTransferLongitudinal; self.loadTransferLateral = loadTransferLateral
        self.wheelSpin = wheelSpin; self.gear = gear; self.rpm = rpm
        self.surfaceFront = surfaceFront; self.surfaceRear = surfaceRear; self.isDrifting = isDrifting
    }

    /// A car at rest on asphalt in neutral.
    public static let atRest = VehicleDynamicsState(
        forwardMps: 0, lateralMps: 0, yawRate: 0, slipAngleFront: 0, slipAngleRear: 0, loadTransferLongitudinal: 0,
        loadTransferLateral: 0, wheelSpin: 0, gear: 0, rpm: 0, surfaceFront: .asphalt, surfaceRear: .asphalt,
        isDrifting: false)
}
