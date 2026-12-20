// Owner: technical-architect (contract). Do not edit; ask the architect.
//
// Traffic AI, police AI and enforcement cameras are separate modules (TrafficAI, PoliceAI, Enforcement)
// that see only these protocols and value types. Each can be unit-tested with a fake `RoadQuerying`
// (for example a straight 3-lane road) and scripted player states, without the rest of the game.

/// Read-only queries on the road network of the loaded sections. Implemented by `RoadNetwork.RoadGraph`.
public protocol RoadQuerying: Sendable {
    /// Metres from start line to finish line along the route.
    var routeLengthMetres: Double { get }
    /// Player spawn pose on the start line (`RoutePathData.start` of the first loaded section).
    var startPose: Pose { get }
    /// Projects a world position onto the nearest drivable lane centre within `maxDistance`.
    func locate(_ position: Vec3, maxDistance: Double) -> RoadLocation?
    /// World pose on a lane centre at `distance` metres from the lane's road start.
    func pose(on lane: LaneRef, atDistance distance: Double) -> Pose?
    /// Length of a road in metres.
    func length(of road: RoadID) -> Double
    /// Lanes of a road (count and kinds), left to right in the road's direction.
    func lanes(of road: RoadID) -> [LaneInfo]
    /// Roads/lanes a vehicle can continue onto at the end of `lane` (empty = dead end or side-road block).
    func successors(of lane: LaneRef) -> [LaneRef]
    /// Posted limit at a point on a road.
    func speedLimitMph(on road: RoadID, atDistance distance: Double) -> Int
    /// Signal controlling the end of a lane, with the stop line distance, if any.
    func signal(controlling lane: LaneRef) -> (id: SignalID, stopLineDistance: Double)?
    /// True if nothing solid (building, terrain, bridge deck, tunnel wall) blocks the segment (R-POL-6).
    func lineOfSight(from: Vec3, to: Vec3) -> Bool
    /// True if `position` is under cover from the air: tunnel, underpass, flyover, bridge (R-POL-6).
    func isUnderCover(_ position: Vec3) -> Bool
    /// Converts a world position into route terms (distance along the route, lateral offset, side road).
    func routePosition(of position: Vec3) -> RoutePosition?
    /// Enforcement cameras in the loaded sections, in route order.
    var cameras: [CameraData] { get }
    /// Outward unit normal (plan view) of the angled kerb of a lane-drop taper, for a point just off the road.
    /// Nil when the nearest drivable surface within `maxDistance` (distance to the surface, not to a lane centre)
    /// has no taper at that point; a surface with a taper wins ties within 0.05 m, so the joint with the wider
    /// road never reads as an end wall. Callers use their normal rule when it is nil.
    func taperNormal(near position: Vec3, maxDistance: Double) -> Vec2?
    /// What is under `position` (plan view; `y` picks the level where roads stack): lanes, lines, hard shoulder,
    /// kerb, verge or gravel, with height and normal (T-093 C5). Nil when no road data covers the point (off the
    /// map, or an implementation without edge data); callers then keep the M1 rule "outside the lanes is a wall".
    func surface(at position: Vec3) -> SurfaceSample?
    /// The nearest solid barrier line (route `BarrierData`, `EdgeSide.barrier`, structure parapets and walls)
    /// within `maxDistance` in plan view, on the level of `position`. Nil when none is that close.
    ///
    /// Kerbs are not barriers. How junction and edge features answer:
    /// - Raised junction island (`JunctionSurface.Island.raised == true`): its outline is a barrier line of kind
    ///   `.island`, `heightMetres` = the junction's `kerbHeightMetres`, normal pointing out of the island. GameCore
    ///   decides from that height and its tuning whether the car strikes it as a wall or mounts it. Inside the
    ///   outline, `surface(at:)` answers `.kerb` at carriageway height + kerb height.
    /// - Painted island (`raised == false`): no barrier; `surface(at:)` answers `.line` (hatching), drivable.
    /// - Junction outline kerb (outline edges that are not road mouths, `kerbHeightMetres > 0`) and road edge
    ///   `kerb` bands: no barrier; `surface(at:)` answers `.kerb` across the kerb, then the band beyond it
    ///   (footway, verge). Crossing into `.kerb` is a kerb strike, not a wall hit.
    func barrier(near position: Vec3, maxDistance: Double) -> BarrierHit?
}

extension RoadQuerying {
    /// Roads without tapers (fakes, old route files).
    public func taperNormal(near position: Vec3, maxDistance: Double) -> Vec2? { nil }

    /// Fallback for roads without edge data (fakes, route format 1): asphalt anywhere within a lane's width of a
    /// lane centre, at that lane's height, flat; nil elsewhere. Lanes are measured from the located lane only, so
    /// it never claims a verge or shoulder exists.
    public func surface(at position: Vec3) -> SurfaceSample? {
        guard let location = locate(position, maxDistance: Self.fallbackSurfaceSearchMetres) else { return nil }
        let laneList = lanes(of: location.lane.road)
        guard laneList.indices.contains(location.lane.lane),
              abs(location.lateralOffset) <= laneList[location.lane.lane].widthMetres / 2,
              let pose = pose(on: location.lane, atDistance: location.distance) else { return nil }
        return SurfaceSample(kind: .asphalt, height: pose.position.y, normal: Vec3(0, 1, 0), road: location.lane.road)
    }

    /// Roads without barrier data have no barriers (M1 physics walls come from the lane edges instead).
    public func barrier(near position: Vec3, maxDistance: Double) -> BarrierHit? { nil }

    /// Search radius of the fallback `surface(at:)`: wider than any lane (UK lanes are at most ~3.7 m), so the
    /// nearest centre is always found from anywhere inside its lane.
    public static var fallbackSurfaceSearchMetres: Double { 5 }
}

public struct RoadLocation: Hashable, Sendable {
    public var lane: LaneRef
    /// Metres from the start of `lane.road`.
    public var distance: Double
    /// Metres from the lane centre, positive = right of travel direction.
    public var lateralOffset: Double
    public init(lane: LaneRef, distance: Double, lateralOffset: Double) {
        self.lane = lane; self.distance = distance; self.lateralOffset = lateralOffset
    }
}

public struct LaneInfo: Hashable, Sendable {
    public var kind: LaneKind
    public var widthMetres: Double
    public init(kind: LaneKind, widthMetres: Double) { self.kind = kind; self.widthMetres = widthMetres }
}

public struct RoutePosition: Hashable, Sendable {
    public var distanceAlongMetres: Double
    public var lateralMetres: Double
    public var onRouteCarriageway: Bool
    public var onSideRoad: Bool
    /// Route direction (yaw) at this point, for wrong-way checks.
    public var routeYaw: Double
    public init(distanceAlongMetres: Double, lateralMetres: Double, onRouteCarriageway: Bool, onSideRoad: Bool, routeYaw: Double) {
        self.distanceAlongMetres = distanceAlongMetres; self.lateralMetres = lateralMetres
        self.onRouteCarriageway = onRouteCarriageway; self.onSideRoad = onSideRoad; self.routeYaw = routeYaw
    }
}

/// What the player's view camera can see, so traffic and police spawn out of view (R-TRF-2, R-POL-1).
public struct ViewCone: Hashable, Sendable {
    public var apex: Vec3
    public var yaw: Double
    public var halfAngleRadians: Double
    public var rangeMetres: Double
    public init(apex: Vec3, yaw: Double, halfAngleRadians: Double, rangeMetres: Double) {
        self.apex = apex; self.yaw = yaw; self.halfAngleRadians = halfAngleRadians; self.rangeMetres = rangeMetres
    }
}

/// Inputs every AI/enforcement step receives. The simulation builds it once per tick.
public struct WorldTick: Sendable {
    public var tick: UInt64
    public var dt: Double
    public var mode: GameMode
    public var clock: GameClock
    public var road: any RoadQuerying
    public var player: VehicleState
    /// Player state at the previous tick (line-crossing tests use both).
    public var previousPlayer: VehicleState
    public var view: ViewCone
    public var signals: [SignalState]
    public init(tick: UInt64, dt: Double, mode: GameMode, clock: GameClock, road: any RoadQuerying,
                player: VehicleState, previousPlayer: VehicleState, view: ViewCone, signals: [SignalState]) {
        self.tick = tick; self.dt = dt; self.mode = mode; self.clock = clock; self.road = road
        self.player = player; self.previousPlayer = previousPlayer; self.view = view; self.signals = signals
    }
}

/// Traffic AI (GDD 4.3). Implemented in the TrafficAI module.
public protocol TrafficModel: Sendable {
    /// Active traffic vehicles, sorted by id.
    var vehicles: [VehicleState] { get }
    /// Spawns, moves, changes lanes and despawns traffic for one tick. `police` lets traffic keep gaps to
    /// police cars too. Draws only from `rng` (stream `.traffic` / `.trafficLaneChange`).
    mutating func step(_ world: WorldTick, police: [VehicleState], ids: inout VehicleIDAllocator,
                       rng: inout SeededGenerator) -> [GameEvent]
    /// A contact with `vehicle` happened at `relativeSpeedMps` (R-TRF-6). Called by the simulation.
    mutating func applyContact(vehicle: VehicleID, relativeSpeedMps: Double)
}

/// Police AI and pursuit rules (GDD 4.7). Implemented in the PoliceAI module.
public protocol PoliceModel: Sendable {
    /// Active police units (cars and helicopter), sorted by id.
    var units: [VehicleState] { get }
    var pursuit: PursuitState { get }
    /// Notoriety from outside police (tickets, red lights, contacts): the simulation forwards these events.
    mutating func notice(_ events: [GameEvent])
    mutating func step(_ world: WorldTick, traffic: [VehicleState], ids: inout VehicleIDAllocator,
                       rng: inout SeededGenerator) -> [GameEvent]
}

/// Road cameras and offences (GDD 4.6). Implemented in the Enforcement module.
public protocol EnforcementModel: Sendable {
    /// Checks camera triggers, warnings and offence rules for one tick and returns warnings, beeps,
    /// flashes and tickets. Ticket effects (time, fine, run end) are applied by the simulation per mode.
    mutating func step(_ world: WorldTick, police: [VehicleState], rng: inout SeededGenerator) -> [GameEvent]
}

/// Hands out `VehicleID`s in spawn order (deterministic). The player is always `VehicleID.player`.
public struct VehicleIDAllocator: Sendable, Hashable, Codable {
    public private(set) var next: UInt32 = 1
    public init() {}
    public mutating func allocate() -> VehicleID {
        defer { next += 1 }
        return VehicleID(next)
    }
}
