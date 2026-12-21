// Owner: technical-architect (contract). Do not edit; ask the architect.

/// The full observable state of a run after a tick. A value: copying it is how GameWorld keeps the
/// previous tick for interpolation and how tests compare runs. Internal bookkeeping that nobody outside
/// GameCore needs stays inside the Simulation implementation, not here.
public struct RunState: Hashable, Codable, Sendable {
    public var setup: RunSetup
    /// Ticks since the run was created (countdown included).
    public var tick: UInt64
    public var phase: RunPhase
    /// Seconds since GO (0 during the countdown). Driven time, penalties excluded.
    public var drivenSeconds: Double
    public var player: VehicleState
    /// Traffic and police, sorted by id. Spawned/despawned vehicles appear/disappear between ticks and are
    /// also announced by `GameEvent.vehicleSpawned/vehicleDespawned`.
    public var vehicles: [VehicleState]
    public var route: RouteProgress
    public var score: ScoreState
    public var penalties: [Penalty]
    public var signals: [SignalState]
    /// Nil outside Shake the Tail.
    public var pursuit: PursuitState?
    public var prompts: Prompts

    public init(
        setup: RunSetup, tick: UInt64, phase: RunPhase, drivenSeconds: Double, player: VehicleState,
        vehicles: [VehicleState], route: RouteProgress, score: ScoreState, penalties: [Penalty],
        signals: [SignalState], pursuit: PursuitState?, prompts: Prompts
    ) {
        self.setup = setup; self.tick = tick; self.phase = phase; self.drivenSeconds = drivenSeconds
        self.player = player; self.vehicles = vehicles; self.route = route; self.score = score
        self.penalties = penalties; self.signals = signals; self.pursuit = pursuit; self.prompts = prompts
    }
}

public enum RunPhase: Hashable, Codable, Sendable {
    /// Inputs are ignored until GO (`modes.json: countdown`).
    case countdown(secondsLeft: Double)
    case running
    case ended(RunOutcome)
}

public enum RunOutcome: String, Hashable, Codable, Sendable {
    /// Time Trial / Clean Licence finish line crossed.
    case finished
    /// Time Trial time cap reached ("Out of time"): points and Coins paid, no medal.
    case outOfTime
    /// Shake the Tail route end ("Made it!").
    case madeIt
    /// Shake the Tail caught meter full.
    case caught
    /// Clean Licence offence.
    case offence
    /// Quit from the pause menu: nothing is paid.
    case quit
}

public struct VehicleState: Hashable, Codable, Sendable {
    public var id: VehicleID
    public var kind: VehicleKind
    public var pose: Pose
    public var speedMps: Double
    /// Front-wheel steer angle, radians (for wheel animation only).
    public var steerAngle: Double
    /// Where the vehicle is on the road network, if on it.
    public var lane: LaneRef?
    public var indicator: Indicator
    public var lights: VehicleLights
    /// Cartoon spin after a crash/wreck; GameWorld animates, GameCore decides.
    public var spinning: Bool
    /// Bounding box size in metres (length, width, height) from `cars.json` / `traffic.json`.
    public var size: Vec3
    /// Dynamic-model detail (slip, load transfer, gear) for cars GameCore drives with the M2 physics; nil for
    /// kinematic vehicles (traffic, M1 physics). Omitted from the JSON when nil, so existing digests hold (T-093 C2).
    public var dynamics: VehicleDynamicsState?

    public init(id: VehicleID, kind: VehicleKind, pose: Pose, speedMps: Double, steerAngle: Double,
                lane: LaneRef?, indicator: Indicator, lights: VehicleLights, spinning: Bool, size: Vec3,
                dynamics: VehicleDynamicsState? = nil) {
        self.id = id; self.kind = kind; self.pose = pose; self.speedMps = speedMps; self.steerAngle = steerAngle
        self.lane = lane; self.indicator = indicator; self.lights = lights; self.spinning = spinning; self.size = size
        self.dynamics = dynamics
    }

    public enum Indicator: String, Hashable, Codable, Sendable { case none, left, right, hazard }

    public struct VehicleLights: OptionSet, Hashable, Codable, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }
        public static let brake = VehicleLights(rawValue: 1 << 0)
        public static let reverse = VehicleLights(rawValue: 1 << 1)
        public static let blueLights = VehicleLights(rawValue: 1 << 2)
        public static let siren = VehicleLights(rawValue: 1 << 3)
        public static let boost = VehicleLights(rawValue: 1 << 4)
    }
}

public enum VehicleKind: Hashable, Codable, Sendable {
    case player(CarID)
    /// `type` is a key of `traffic.json: mix` (e.g. "hatchback", "bus", "cab", "lorry").
    case traffic(type: String)
    case police(marked: Bool)
    case helicopter
}

/// Progress along the route the run follows.
public struct RouteProgress: Hashable, Codable, Sendable {
    /// Metres along the route centreline from the start line.
    public var distanceAlongMetres: Double
    public var totalMetres: Double
    /// Speed limit in force where the player is.
    public var speedLimitMph: Int
    public var onSideRoad: Bool
    public var wrongWay: Bool
    /// Next enforcement camera ahead on the player's carriageway within warning distance, if any.
    public var nextCamera: CameraWarning?

    public init(distanceAlongMetres: Double, totalMetres: Double, speedLimitMph: Int, onSideRoad: Bool,
                wrongWay: Bool, nextCamera: CameraWarning?) {
        self.distanceAlongMetres = distanceAlongMetres; self.totalMetres = totalMetres
        self.speedLimitMph = speedLimitMph; self.onSideRoad = onSideRoad; self.wrongWay = wrongWay
        self.nextCamera = nextCamera
    }
}

public struct CameraWarning: Hashable, Codable, Sendable {
    public var camera: CameraID
    public var type: CameraType
    public var distanceMetres: Double
    public var limitMph: Int
    public init(camera: CameraID, type: CameraType, distanceMetres: Double, limitMph: Int) {
        self.camera = camera; self.type = type; self.distanceMetres = distanceMetres; self.limitMph = limitMph
    }
}

public struct ScoreState: Hashable, Codable, Sendable {
    public var points: Int
    /// Current near-miss chain length (0 = no chain).
    public var chain: Int
    public var chainMultiplier: Double
    /// Seconds left before the chain window expires.
    public var chainSecondsLeft: Double
    public var nearMisses: Int
    /// Metres into the current clean stretch.
    public var cleanStretchMetres: Double
    public var boostMeter: Double
    /// The drift in progress (between `GameEvent.driftStarted` and `driftEnded`), nil otherwise (T-122 C8/C12).
    /// Omitted from the JSON when nil, so digests of runs without drifts are unchanged (D-A25).
    public var drift: DriftScore?
    public init(points: Int, chain: Int, chainMultiplier: Double, chainSecondsLeft: Double, nearMisses: Int,
                cleanStretchMetres: Double, boostMeter: Double, drift: DriftScore? = nil) {
        self.points = points; self.chain = chain; self.chainMultiplier = chainMultiplier
        self.chainSecondsLeft = chainSecondsLeft; self.nearMisses = nearMisses
        self.cleanStretchMetres = cleanStretchMetres; self.boostMeter = boostMeter; self.drift = drift
    }
    public static let zero = ScoreState(points: 0, chain: 0, chainMultiplier: 1, chainSecondsLeft: 0,
                                        nearMisses: 0, cleanStretchMetres: 0, boostMeter: 0)
}

/// A time penalty or fine applied during the run (results screen lists them).
public struct Penalty: Hashable, Codable, Sendable {
    public enum Reason: Hashable, Codable, Sendable {
        case crash, wreck, reset
        case ticket(CameraID, Offence)
    }
    public var reason: Reason
    public var atTick: UInt64
    public var timeSeconds: Double
    public var coinFine: Int
    public init(reason: Reason, atTick: UInt64, timeSeconds: Double, coinFine: Int) {
        self.reason = reason; self.atTick = atTick; self.timeSeconds = timeSeconds; self.coinFine = coinFine
    }
}

public enum Offence: String, Hashable, Codable, Sendable {
    case speeding, averageSpeed, redLight, busLane, boxJunction, policeSighting
}

public struct SignalState: Hashable, Codable, Sendable {
    public enum Aspect: String, Hashable, Codable, Sendable { case red, redAmber, green, amber }
    public var id: SignalID
    public var aspect: Aspect
    public var secondsInAspect: Double
    public init(id: SignalID, aspect: Aspect, secondsInAspect: Double) {
        self.id = id; self.aspect = aspect; self.secondsInAspect = secondsInAspect
    }
}

/// Shake the Tail pursuit state (GDD 4.7).
public struct PursuitState: Hashable, Codable, Sendable {
    public var active: Bool
    public var notoriety: Double
    /// 1...5.
    public var heat: Int
    /// 0...1, fills while no unit has line of sight.
    public var escapeMeter: Double
    /// 0...1, fills while slow with police close.
    public var caughtMeter: Double
    public var anyUnitHasSight: Bool
    public var escapes: Int
    public init(active: Bool, notoriety: Double, heat: Int, escapeMeter: Double, caughtMeter: Double,
                anyUnitHasSight: Bool, escapes: Int) {
        self.active = active; self.notoriety = notoriety; self.heat = heat; self.escapeMeter = escapeMeter
        self.caughtMeter = caughtMeter; self.anyUnitHasSight = anyUnitHasSight; self.escapes = escapes
    }
}

/// Prompts GameUI shows (R-DRV-5, R-DRV-6).
public struct Prompts: Hashable, Codable, Sendable {
    public var wrongWay: Bool
    public var resetOffered: Bool
    public init(wrongWay: Bool, resetOffered: Bool) { self.wrongWay = wrongWay; self.resetOffered = resetOffered }
    public static let none = Prompts(wrongWay: false, resetOffered: false)
}
