// Owner: qa-engineer (starter written by technical-architect in T-003).
import CoreContracts

/// A straight one-way road heading north (-Z) from z = 0, for unit tests of TrafficAI, PoliceAI and
/// Enforcement without real map data. Lane 0 is the left (west) lane.
public struct StraightRoad: RoadQuerying {
    public let road: RoadID = "straight"
    public let laneCount: Int
    public let laneWidth: Double
    public let lengthMetres: Double
    public let limitMph: Int
    public let cameras: [CameraData]

    public init(laneCount: Int = 3, laneWidth: Double = 3.65, lengthMetres: Double = 4000, limitMph: Int = 50,
                cameras: [CameraData] = []) {
        self.laneCount = laneCount; self.laneWidth = laneWidth; self.lengthMetres = lengthMetres
        self.limitMph = limitMph; self.cameras = cameras
    }

    private var halfWidth: Double { Double(laneCount) * laneWidth / 2 }
    public func laneCentreX(_ lane: Int) -> Double { -halfWidth + laneWidth * (Double(lane) + 0.5) }

    public var routeLengthMetres: Double { lengthMetres }
    /// The start line across every lane at distance 0 (like a route file's `startLine`).
    public var startLine: LineSegment { LineSegment(a: Vec3(-halfWidth, 0, 0), b: Vec3(halfWidth, 0, 0)) }
    /// The middle of the start line facing along the road, as in route files (spawn on the line, not off it).
    public var startPose: Pose {
        let line = startLine
        return Pose(position: (line.a + line.b) / 2, yaw: 0)
    }

    public func locate(_ position: Vec3, maxDistance: Double) -> RoadLocation? {
        let d = -position.z
        guard d >= -maxDistance, d <= lengthMetres + maxDistance else { return nil }
        let raw = Int(((position.x + halfWidth) / laneWidth).rounded(.down))
        let lane = min(max(raw, 0), laneCount - 1)
        let lateral = position.x - laneCentreX(lane)
        guard abs(lateral) <= maxDistance + laneWidth / 2 else { return nil }
        return RoadLocation(lane: LaneRef(road: road, lane: lane), distance: min(max(d, 0), lengthMetres), lateralOffset: lateral)
    }

    public func pose(on lane: LaneRef, atDistance distance: Double) -> Pose? {
        guard lane.road == road, (0..<laneCount).contains(lane.lane) else { return nil }
        return Pose(position: Vec3(laneCentreX(lane.lane), 0, -distance), yaw: 0)
    }

    public func length(of road: RoadID) -> Double { road == self.road ? lengthMetres : 0 }
    public func lanes(of road: RoadID) -> [LaneInfo] {
        road == self.road ? Array(repeating: LaneInfo(kind: .general, widthMetres: laneWidth), count: laneCount) : []
    }
    public func successors(of lane: LaneRef) -> [LaneRef] { [] }
    public func speedLimitMph(on road: RoadID, atDistance distance: Double) -> Int { limitMph }
    public func signal(controlling lane: LaneRef) -> (id: SignalID, stopLineDistance: Double)? { nil }
    public func lineOfSight(from: Vec3, to: Vec3) -> Bool { true }
    public func isUnderCover(_ position: Vec3) -> Bool { false }
    public func routePosition(of position: Vec3) -> RoutePosition? {
        RoutePosition(distanceAlongMetres: -position.z, lateralMetres: position.x, onRouteCarriageway: true,
                      onSideRoad: false, routeYaw: 0)
    }
}

/// Builds a player `VehicleState` for tests (size = length, width, height of the slice car).
public func testPlayer(at position: Vec3 = .zero, speedMps: Double = 0) -> VehicleState {
    VehicleState(id: .player, kind: .player("nippy"), pose: Pose(position: position, yaw: 0), speedMps: speedMps,
                 steerAngle: 0, lane: nil, indicator: .none, lights: [], spinning: false, size: Vec3(3.9, 1.75, 1.5))
}

/// A `WorldTick` on a `StraightRoad` for tests.
public func testTick(road: StraightRoad = StraightRoad(), player: VehicleState = testPlayer(), mode: GameMode = .timeTrial,
                     tick: UInt64 = 0) -> WorldTick {
    WorldTick(tick: tick, dt: TickRate.standard.dt, mode: mode, clock: GameClock(weekday: 2, secondsSinceMidnight: 50_400),
              road: road, player: player, previousPlayer: player,
              view: ViewCone(apex: player.pose.position, yaw: 0, halfAngleRadians: 0.6, rangeMetres: 400), signals: [])
}
