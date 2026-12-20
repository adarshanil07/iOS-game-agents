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

    // T-093 fix round 1 additions. Each is omitted from the JSON while it holds its default, so encodings
    // written before they existed are unchanged and still decode.

    /// Assists that changed the car's controls or forces on this tick (HUD lights, haptics, audio).
    public var assistsActive: ActiveAssists
    /// True while the handbrake is applied (from `PlayerInput.held`, after any GameCore rule).
    public var handbrakeEngaged: Bool
    /// Vertical velocity of the body, m/s, positive = up (kerb kicks, crests, landing). 0 on flat ground.
    public var verticalMps: Double
    /// True on the tick a wheel strikes a kerb (crosses into `RoadSurfaceKind.kerb`); the kick is in `verticalMps`.
    public var kerbStrike: Bool
    /// Surface under each wheel when the two wheels of an axle differ (one side on the verge). Nil = each wheel
    /// is on its axle's surface (`surfaceFront`, `surfaceRear`). When set, the axle fields hold the lower-grip
    /// wheel of the axle.
    public var wheelSurfaces: WheelSurfaces?

    /// Assists that acted on one tick.
    public struct ActiveAssists: OptionSet, Hashable, Codable, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }
        public static let abs = ActiveAssists(rawValue: 1 << 0)
        public static let traction = ActiveAssists(rawValue: 1 << 1)
        public static let stability = ActiveAssists(rawValue: 1 << 2)
        public static let steering = ActiveAssists(rawValue: 1 << 3)
        public static let counterSteer = ActiveAssists(rawValue: 1 << 4)
    }

    /// Surface under each of the four wheels.
    public struct WheelSurfaces: Hashable, Codable, Sendable {
        public var frontLeft: RoadSurfaceKind
        public var frontRight: RoadSurfaceKind
        public var rearLeft: RoadSurfaceKind
        public var rearRight: RoadSurfaceKind
        public init(frontLeft: RoadSurfaceKind, frontRight: RoadSurfaceKind, rearLeft: RoadSurfaceKind,
                    rearRight: RoadSurfaceKind) {
            self.frontLeft = frontLeft; self.frontRight = frontRight; self.rearLeft = rearLeft; self.rearRight = rearRight
        }
    }

    public init(forwardMps: Double, lateralMps: Double, yawRate: Double, slipAngleFront: Double, slipAngleRear: Double,
                loadTransferLongitudinal: Double, loadTransferLateral: Double, wheelSpin: Double, gear: Int, rpm: Double,
                surfaceFront: RoadSurfaceKind, surfaceRear: RoadSurfaceKind, isDrifting: Bool,
                assistsActive: ActiveAssists = [], handbrakeEngaged: Bool = false, verticalMps: Double = 0,
                kerbStrike: Bool = false, wheelSurfaces: WheelSurfaces? = nil) {
        self.forwardMps = forwardMps; self.lateralMps = lateralMps; self.yawRate = yawRate
        self.slipAngleFront = slipAngleFront; self.slipAngleRear = slipAngleRear
        self.loadTransferLongitudinal = loadTransferLongitudinal; self.loadTransferLateral = loadTransferLateral
        self.wheelSpin = wheelSpin; self.gear = gear; self.rpm = rpm
        self.surfaceFront = surfaceFront; self.surfaceRear = surfaceRear; self.isDrifting = isDrifting
        self.assistsActive = assistsActive; self.handbrakeEngaged = handbrakeEngaged; self.verticalMps = verticalMps
        self.kerbStrike = kerbStrike; self.wheelSurfaces = wheelSurfaces
    }

    /// A car at rest on asphalt in neutral.
    public static let atRest = VehicleDynamicsState(
        forwardMps: 0, lateralMps: 0, yawRate: 0, slipAngleFront: 0, slipAngleRear: 0, loadTransferLongitudinal: 0,
        loadTransferLateral: 0, wheelSpin: 0, gear: 0, rpm: 0, surfaceFront: .asphalt, surfaceRear: .asphalt,
        isDrifting: false)

    private enum CodingKeys: String, CodingKey {
        case forwardMps, lateralMps, yawRate, slipAngleFront, slipAngleRear, loadTransferLongitudinal,
             loadTransferLateral, wheelSpin, gear, rpm, surfaceFront, surfaceRear, isDrifting
        case assistsActive, handbrakeEngaged, verticalMps, kerbStrike, wheelSurfaces
    }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(forwardMps: try c.decode(Double.self, forKey: .forwardMps),
                  lateralMps: try c.decode(Double.self, forKey: .lateralMps),
                  yawRate: try c.decode(Double.self, forKey: .yawRate),
                  slipAngleFront: try c.decode(Double.self, forKey: .slipAngleFront),
                  slipAngleRear: try c.decode(Double.self, forKey: .slipAngleRear),
                  loadTransferLongitudinal: try c.decode(Double.self, forKey: .loadTransferLongitudinal),
                  loadTransferLateral: try c.decode(Double.self, forKey: .loadTransferLateral),
                  wheelSpin: try c.decode(Double.self, forKey: .wheelSpin),
                  gear: try c.decode(Int.self, forKey: .gear),
                  rpm: try c.decode(Double.self, forKey: .rpm),
                  surfaceFront: try c.decode(RoadSurfaceKind.self, forKey: .surfaceFront),
                  surfaceRear: try c.decode(RoadSurfaceKind.self, forKey: .surfaceRear),
                  isDrifting: try c.decode(Bool.self, forKey: .isDrifting),
                  assistsActive: try c.decodeIfPresent(ActiveAssists.self, forKey: .assistsActive) ?? [],
                  handbrakeEngaged: try c.decodeIfPresent(Bool.self, forKey: .handbrakeEngaged) ?? false,
                  verticalMps: try c.decodeIfPresent(Double.self, forKey: .verticalMps) ?? 0,
                  kerbStrike: try c.decodeIfPresent(Bool.self, forKey: .kerbStrike) ?? false,
                  wheelSurfaces: try c.decodeIfPresent(WheelSurfaces.self, forKey: .wheelSurfaces))
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(forwardMps, forKey: .forwardMps)
        try c.encode(lateralMps, forKey: .lateralMps)
        try c.encode(yawRate, forKey: .yawRate)
        try c.encode(slipAngleFront, forKey: .slipAngleFront)
        try c.encode(slipAngleRear, forKey: .slipAngleRear)
        try c.encode(loadTransferLongitudinal, forKey: .loadTransferLongitudinal)
        try c.encode(loadTransferLateral, forKey: .loadTransferLateral)
        try c.encode(wheelSpin, forKey: .wheelSpin)
        try c.encode(gear, forKey: .gear)
        try c.encode(rpm, forKey: .rpm)
        try c.encode(surfaceFront, forKey: .surfaceFront)
        try c.encode(surfaceRear, forKey: .surfaceRear)
        try c.encode(isDrifting, forKey: .isDrifting)
        if !assistsActive.isEmpty { try c.encode(assistsActive, forKey: .assistsActive) }
        if handbrakeEngaged { try c.encode(handbrakeEngaged, forKey: .handbrakeEngaged) }
        if verticalMps != 0 { try c.encode(verticalMps, forKey: .verticalMps) }
        if kerbStrike { try c.encode(kerbStrike, forKey: .kerbStrike) }
        try c.encodeIfPresent(wheelSurfaces, forKey: .wheelSurfaces)
    }
}
