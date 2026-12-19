// Owner: gameplay-engineer (T-023). T-025 review shoulds and the unseen van pass (GDD 4.6.1, D-42).
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import Enforcement

private let mps = 0.44704

private func vanCandidate(_ id: String, at distance: Double) -> CameraData {
    CameraData(id: CameraID(id), type: .mobileVan, origin: .design, illustrative: true, position: Vec3(-8, 0, -distance),
               enforcesRoad: RoadID("straight"), facingVerified: true,
               triggerLine: LineSegment(a: Vec3(-8, 0, -distance), b: Vec3(8, 0, -distance)), triggerDistance: distance,
               exitLine: nil, exitDistance: nil, limitMph: 50, anchor: nil, source: [])
}

private func fixedCamera(at distance: Double) -> CameraData {
    CameraData(id: "cam", type: .fixedSpeed, origin: .osm, illustrative: false, position: Vec3(8, 0, -distance),
               enforcesRoad: RoadID("straight"), facingVerified: true,
               triggerLine: LineSegment(a: Vec3(-8, 0, -distance), b: Vec3(8, 0, -distance)), triggerDistance: distance,
               exitLine: nil, exitDistance: nil, limitMph: 50, anchor: nil, source: [])
}

private func tuning() throws -> EnforcementTuning {
    try TuningLoader(source: .directory(repoTuning)).load(EnforcementTuning.self)
}

@Suite struct DrivingEnforcementTests {
    // MARK: Unseen van pass (D-42)

    /// One pass of van1 (at 930 m) from 800 m to 1000 m, 1 m a tick. `busUntil` keeps a bus between van and
    /// player while the player's distance is below it. `mphAt` gives the speed at each distance.
    func passVan(busUntil: Double, mphAt: (Double) -> Double) throws -> [GameEvent] {
        let road = StraightRoad(lengthMetres: 6000, cameras: [vanCandidate("r1s1_van1", at: 930)])
        let run = VanRunInfo(mode: .timeTrial, sections: ["r1s1"], vanSeed: 1, firstRun: true, firstRunCandidate: "r1s1_van1")
        var enforcer = try CameraEnforcer(tuning: tuning(), mphToMps: mps, road: road, run: run)
        var rng = SeededGenerator.stream(.enforcement, seed: 1)
        var events: [GameEvent] = []
        var z = 800.0
        while z < 1000 {
            let previous = testPlayer(at: Vec3(0, 0, -z), speedMps: mphAt(z) * mps)
            z += 1
            let bus = VehicleState(id: VehicleID(3), kind: .traffic(type: "bus"),
                                   pose: Pose(position: Vec3(-4, 0, -(z + 930) / 2), yaw: 0), speedMps: 0, steerAngle: 0,
                                   lane: nil, indicator: .none, lights: [], spinning: false, size: Vec3(12, 2.5, 3.0))
            enforcer.updateTraffic(z < busUntil ? [bus] : [])
            var world = testTick(road: road, player: testPlayer(at: Vec3(0, 0, -z), speedMps: mphAt(z) * mps))
            world.previousPlayer = previous
            events += enforcer.step(world, police: [], rng: &rng)
        }
        return events
    }

    @Test func speeding_behind_a_tall_vehicle_on_every_speeding_tick_is_an_unseen_pass_with_no_legal_pass_event() throws {
        let events = try passVan(busUntil: 2000) { _ in 58 }
        #expect(events.tickets.isEmpty)
        #expect(events.flashes.isEmpty)
        #expect(events.legalPasses.isEmpty)
    }

    @Test func the_same_speeding_pass_without_the_bus_is_ticketed() throws {
        let events = try passVan(busUntil: 0) { _ in 58 }
        #expect(events.tickets.count == 1)
        #expect(events.legalPasses.isEmpty)
    }

    @Test func a_legal_speed_behind_the_bus_is_still_a_legal_pass() throws {
        let events = try passVan(busUntil: 2000) { _ in 56 }
        #expect(events.tickets.isEmpty)
        #expect(events.legalPasses == [CameraID("r1s1_van1")])
    }

    @Test func speeding_unseen_early_in_the_zone_then_slowing_down_in_view_is_still_not_a_legal_pass() throws {
        // The bus hides the player while they speed; once the bus is gone they are legal. Never ticketed, never legal.
        let events = try passVan(busUntil: 900) { $0 < 880 ? 58 : 56 }
        #expect(events.tickets.isEmpty)
        #expect(events.legalPasses.isEmpty)
    }

    // MARK: A moment off the road keeps the pass

    /// A road that cannot find the player for one chosen tick (a `locate` blip).
    struct BlipRoad: RoadQuerying {
        let base: StraightRoad
        let blipAt: Range<Double>
        var routeLengthMetres: Double { base.routeLengthMetres }
        var startPose: Pose { base.startPose }
        var cameras: [CameraData] { base.cameras }
        func locate(_ p: Vec3, maxDistance: Double) -> RoadLocation? { blipAt.contains(-p.z) ? nil : base.locate(p, maxDistance: maxDistance) }
        func pose(on lane: LaneRef, atDistance d: Double) -> Pose? { base.pose(on: lane, atDistance: d) }
        func length(of road: RoadID) -> Double { base.length(of: road) }
        func lanes(of road: RoadID) -> [LaneInfo] { base.lanes(of: road) }
        func successors(of lane: LaneRef) -> [LaneRef] { [] }
        func speedLimitMph(on road: RoadID, atDistance d: Double) -> Int { base.limitMph }
        func signal(controlling lane: LaneRef) -> (id: SignalID, stopLineDistance: Double)? { nil }
        func lineOfSight(from: Vec3, to: Vec3) -> Bool { true }
        func isUnderCover(_ p: Vec3) -> Bool { false }
        func routePosition(of p: Vec3) -> RoutePosition? { base.routePosition(of: p) }
    }

    @Test func a_locate_blip_between_two_crossings_does_not_give_a_second_ticket() throws {
        let base = StraightRoad(lengthMetres: 6000, cameras: [fixedCamera(at: 500)])
        let road = BlipRoad(base: base, blipAt: 499..<501)
        var enforcer = try CameraEnforcer(tuning: tuning(), mphToMps: mps, road: road,
                                          run: VanRunInfo(mode: .freeRoam, sections: ["t1s1"], vanSeed: 1))
        var rng = SeededGenerator.stream(.enforcement, seed: 1)
        var events: [GameEvent] = []
        // Over the line (ticket), back behind it, then over it again with a blip in between.
        let path: [Double] = [480, 495, 498, 503, 510, 520, 510, 503, 500.5, 497, 495, 498, 499.5, 502, 505]
        for i in 1..<path.count {
            let player = testPlayer(at: Vec3(0, 0, -path[i]), speedMps: 30)
            let world = WorldTick(tick: UInt64(i), dt: TickRate.standard.dt, mode: .freeRoam,
                                  clock: GameClock(weekday: 2, secondsSinceMidnight: 50_400), road: road, player: player,
                                  previousPlayer: testPlayer(at: Vec3(0, 0, -path[i - 1]), speedMps: 30),
                                  view: ViewCone(apex: player.pose.position, yaw: 0, halfAngleRadians: 0.6, rangeMetres: 400),
                                  signals: [])
            events += enforcer.step(world, police: [], rng: &rng)
        }
        #expect(events.flashes.count == 1)
        #expect(events.tickets.count == 1)
    }

    // MARK: Far cameras and geometry

    @Test func cameras_far_from_the_player_do_not_flash_traffic_but_near_ones_do() throws {
        func flashes(cameraAt distance: Double) throws -> Int {
            let road = StraightRoad(lengthMetres: 20_000, cameras: [fixedCamera(at: distance)])
            var enforcer = try CameraEnforcer(tuning: tuning(), mphToMps: mps, road: road,
                                              run: VanRunInfo(mode: .freeRoam, sections: ["t1s1"], vanSeed: 1))
            var rng = SeededGenerator.stream(.enforcement, seed: 1)
            var total = 0
            for z in stride(from: distance - 6, through: distance + 6, by: 1.0) {
                let car = VehicleState(id: VehicleID(9), kind: .traffic(type: "hatchback"),
                                       pose: Pose(position: Vec3(0, 0, -z), yaw: 0), speedMps: 40, steerAngle: 0, lane: nil,
                                       indicator: .none, lights: [], spinning: false, size: Vec3(4, 1.8, 1.5))
                enforcer.updateTraffic([car])
                let player = testPlayer(at: Vec3(0, 0, -100), speedMps: 10)
                _ = enforcer.step(testTick(road: road, player: player, mode: .freeRoam), police: [], rng: &rng)
                total += enforcer.trafficFlashes.count
            }
            return total
        }
        #expect(try flashes(cameraAt: 400) >= 1)          // near the player: the AI car is flashed
        #expect(try flashes(cameraAt: 5_000) == 0)        // far away: not worked on this tick
    }

    @Test func segment_hit_test_against_a_car_footprint() {
        let car = VehicleState(id: VehicleID(1), kind: .traffic(type: "bus"), pose: Pose(position: .zero, yaw: 0), speedMps: 0,
                               steerAngle: 0, lane: nil, indicator: .none, lights: [], spinning: false, size: Vec3(4, 2, 3))
        #expect(EnforcementGeometry.segment(from: Vec3(-5, 0, 0), to: Vec3(5, 0, 0), hits: car))        // through the middle
        #expect(!EnforcementGeometry.segment(from: Vec3(-5, 0, 5), to: Vec3(5, 0, 5), hits: car))       // passes in front
        #expect(!EnforcementGeometry.segment(from: Vec3(3, 0, -5), to: Vec3(3, 0, 5), hits: car))       // parallel, outside the width
        #expect(EnforcementGeometry.segment(from: Vec3(0.5, 0, -5), to: Vec3(0.5, 0, 5), hits: car))    // parallel, inside
        #expect(EnforcementGeometry.segment(from: Vec3(0, 0, 0), to: Vec3(0, 0, 0.1), hits: car))       // inside the box
        #expect(!EnforcementGeometry.segment(from: Vec3(5, 0, 5), to: Vec3(2, 0, 4), hits: car))        // stops short
    }
}
