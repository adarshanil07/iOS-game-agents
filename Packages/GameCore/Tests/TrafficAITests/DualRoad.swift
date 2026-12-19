// Owner: gameplay-engineer (T-024b). A synthetic road with an opposing carriageway and signals, for TrafficAI tests.
import Foundation
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

/// Road "main" runs north (-Z) from z = 0 with `laneCount` lanes centred on x = 0. Road "oncoming" runs south (+Z)
/// from z = -length to z = 0, centred on x = `medianX`. Lane 0 is the left lane in each travel direction.
struct DualRoad: RoadQuerying {
    let laneCount: Int
    let oncomingLaneCount: Int
    let laneWidth = 3.65
    let lengthMetres: Double
    let medianX = 9.0
    let limitMph = 50
    /// Signal at the end of lane `LaneRef(road:, lane:)` of a road.
    var signals: [RoadID: (id: SignalID, stopLineDistance: Double)] = [:]
    let cameras: [CameraData] = []

    init(laneCount: Int = 2, oncomingLaneCount: Int = 2, lengthMetres: Double = 20_000) {
        self.laneCount = laneCount; self.oncomingLaneCount = oncomingLaneCount; self.lengthMetres = lengthMetres
    }

    static let main: RoadID = "main"
    static let oncoming: RoadID = "oncoming"
    static let opposing: [RoadID: [RoadID]] = [main: [oncoming], oncoming: [main]]

    func laneCentreX(_ road: RoadID, _ lane: Int) -> Double {
        if road == Self.main { return -Double(laneCount) * laneWidth / 2 + laneWidth * (Double(lane) + 0.5) }
        return medianX + Double(oncomingLaneCount) * laneWidth / 2 - laneWidth * (Double(lane) + 0.5)
    }
    func count(_ road: RoadID) -> Int { road == Self.main ? laneCount : road == Self.oncoming ? oncomingLaneCount : 0 }

    var routeLengthMetres: Double { lengthMetres }
    var startPose: Pose { Pose(position: .zero, yaw: 0) }

    func locate(_ position: Vec3, maxDistance: Double) -> RoadLocation? {
        var best: (RoadLocation, Double)?
        for road in [Self.main, Self.oncoming] {
            for lane in 0..<count(road) {
                let lateral = position.x - laneCentreX(road, lane)
                let signedLateral = road == Self.main ? lateral : -lateral
                let along = road == Self.main ? -position.z : lengthMetres + position.z
                guard abs(lateral) <= laneWidth / 2, along >= -maxDistance, along <= lengthMetres + maxDistance else { continue }
                let loc = RoadLocation(lane: LaneRef(road: road, lane: lane), distance: min(max(along, 0), lengthMetres),
                                       lateralOffset: signedLateral)
                if best == nil || abs(lateral) < best!.1 { best = (loc, abs(lateral)) }
            }
        }
        return best?.0
    }

    func pose(on lane: LaneRef, atDistance distance: Double) -> Pose? {
        guard (0..<count(lane.road)).contains(lane.lane) else { return nil }
        let d = min(max(distance, 0), lengthMetres)
        if lane.road == Self.main { return Pose(position: Vec3(laneCentreX(lane.road, lane.lane), 0, -d), yaw: 0) }
        return Pose(position: Vec3(laneCentreX(lane.road, lane.lane), 0, -lengthMetres + d), yaw: .pi)
    }

    func length(of road: RoadID) -> Double { count(road) > 0 ? lengthMetres : 0 }
    func lanes(of road: RoadID) -> [LaneInfo] { Array(repeating: LaneInfo(kind: .general, widthMetres: laneWidth), count: count(road)) }
    func successors(of lane: LaneRef) -> [LaneRef] { [] }
    func speedLimitMph(on road: RoadID, atDistance distance: Double) -> Int { limitMph }
    func signal(controlling lane: LaneRef) -> (id: SignalID, stopLineDistance: Double)? { signals[lane.road] }
    func lineOfSight(from: Vec3, to: Vec3) -> Bool { true }
    func isUnderCover(_ position: Vec3) -> Bool { false }
    func routePosition(of position: Vec3) -> RoutePosition? {
        RoutePosition(distanceAlongMetres: -position.z, lateralMetres: position.x, onRouteCarriageway: true, onSideRoad: false, routeYaw: 0)
    }
}

/// Like `Harness`, for a `DualRoad`, with scriptable signals.
struct DualHarness {
    var director: TrafficDirector
    var rng: SeededGenerator
    var ids = VehicleIDAllocator()
    var road: DualRoad
    var player: VehicleState
    var signals: [SignalState] = []
    var tick: UInt64 = 0
    let dt = TickRate.standard.dt

    init(tuning: TrafficTuning? = nil, road: DualRoad = DualRoad(), opposing: Bool = true, seed: UInt64 = 7,
         playerDistance: Double = 1000, playerSpeed: Double = 0, playerLane: Int = 1, classes: [RoadID: RoadClass]? = nil) throws {
        let tuning = try tuning ?? realTrafficTuning()
        let tags = TrafficRoadTags(classByRoad: classes ?? [DualRoad.main: .primary, DualRoad.oncoming: .primary],
                                   opposing: opposing ? DualRoad.opposing : [:])
        director = try TrafficDirector(tuning: tuning, mphToMps: mphToMps, tags: tags)
        rng = SeededGenerator.stream(.traffic, seed: seed)
        self.road = road
        player = testPlayer(at: Vec3(road.laneCentreX(DualRoad.main, playerLane), 0, -playerDistance), speedMps: playerSpeed)
    }

    var playerDistance: Double { -player.pose.position.z }

    @discardableResult
    mutating func step() -> [GameEvent] {
        let previous = player
        player.pose.position.z -= player.speedMps * dt
        var world = testTick(road: StraightRoad(), player: player, tick: tick)
        world = WorldTick(tick: tick, dt: dt, mode: .timeTrial, clock: world.clock, road: road, player: player, previousPlayer: previous,
                          view: ViewCone(apex: player.pose.position, yaw: 0, halfAngleRadians: 0.6, rangeMetres: 100), signals: signals)
        tick += 1
        return director.step(world, police: [], ids: &ids, rng: &rng)
    }

    func isOncoming(_ v: VehicleState) -> Bool { v.lane?.road == DualRoad.oncoming }
    /// Distance along the road the vehicle drives on.
    func distance(of v: VehicleState) -> Double { isOncoming(v) ? v.pose.position.z + road.lengthMetres : -v.pose.position.z }
}
