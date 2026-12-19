// Owner: gameplay-engineer (T-046). GameEvent.cameraPassed emission (T-044 report, D-A17).
import Testing
import CoreContracts
import CoreTestSupport
@testable import Enforcement

/// A `StraightRoad` whose carriageway can be switched off over a distance range and whose sight line can be cut.
struct TweakedRoad: RoadQuerying {
    var base: StraightRoad
    var offBetween: ClosedRange<Double>?
    var sight = true
    var routeLengthMetres: Double { base.routeLengthMetres }
    var startPose: Pose { base.startPose }
    var cameras: [CameraData] { base.cameras }
    func locate(_ p: Vec3, maxDistance: Double) -> RoadLocation? { base.locate(p, maxDistance: maxDistance) }
    func pose(on lane: LaneRef, atDistance d: Double) -> Pose? { base.pose(on: lane, atDistance: d) }
    func length(of road: RoadID) -> Double { base.length(of: road) }
    func lanes(of road: RoadID) -> [LaneInfo] { base.lanes(of: road) }
    func successors(of lane: LaneRef) -> [LaneRef] { base.successors(of: lane) }
    func speedLimitMph(on road: RoadID, atDistance d: Double) -> Int { base.speedLimitMph(on: road, atDistance: d) }
    func signal(controlling lane: LaneRef) -> (id: SignalID, stopLineDistance: Double)? { nil }
    func lineOfSight(from: Vec3, to: Vec3) -> Bool { sight }
    func isUnderCover(_ position: Vec3) -> Bool { false }
    func routePosition(of position: Vec3) -> RoutePosition? {
        guard var rp = base.routePosition(of: position) else { return nil }
        if let off = offBetween, off.contains(rp.distanceAlongMetres) { rp.onRouteCarriageway = false }
        return rp
    }
}

@Suite struct CameraPassedTests {
    let van = vanCandidate("v", at: 1000)

    func passed(_ events: [GameEvent], _ id: String) -> Int {
        events.filter { if case .cameraPassed(let c) = $0 { c == CameraID(id) } else { false } }.count
    }

    /// Steps through the listed player distances (metres along the road), one tick each.
    func run(_ e: inout CameraEnforcer, _ road: TweakedRoad, _ path: [Double], mph: Double) -> [GameEvent] {
        var rng = SeededGenerator.stream(.enforcement, seed: 1)
        var events: [GameEvent] = []
        var previous = path[0]
        for (tick, z) in path.dropFirst().enumerated() {
            var world = testTick(road: StraightRoad(), player: testPlayer(at: Vec3(0, 0, -z), speedMps: mph * mphToMps), tick: UInt64(tick))
            world.previousPlayer = testPlayer(at: Vec3(0, 0, -previous), speedMps: mph * mphToMps)
            world = WorldTick(tick: world.tick, dt: world.dt, mode: world.mode, clock: world.clock, road: road, player: world.player,
                              previousPlayer: world.previousPlayer, view: world.view, signals: [])
            events += e.step(world, police: [], rng: &rng)
            previous = z
        }
        return events
    }

    func vanEnforcer(_ road: TweakedRoad) throws -> CameraEnforcer {
        try CameraEnforcer(tuning: realTuning(), mphToMps: mphToMps, road: road, run: firstRunVan("v"))
    }

    func firstRunVan(_ id: String) -> VanRunInfo {
        VanRunInfo(mode: .timeTrial, sections: [SectionID("r1s1")], vanSeed: 1, firstRun: true, firstRunCandidate: CameraID(id))
    }

    static func metres(_ a: Double, _ b: Double) -> [Double] { Array(stride(from: a, through: b, by: b >= a ? 1 : -1)) }

    @Test func a_legal_van_pass_sends_one_cameraPassed_after_cameraPassedLegally() throws {
        let road = TweakedRoad(base: StraightRoad(lengthMetres: 6000, cameras: [van]))
        var e = try vanEnforcer(road)
        let events = run(&e, road, Self.metres(700, 1100), mph: 50)
        #expect(passed(events, "v") == 1)
        #expect(events.legalPasses == [CameraID("v")])
        let legal = events.firstIndex { if case .cameraPassedLegally = $0 { true } else { false } }
        let done = events.firstIndex { if case .cameraPassed = $0 { true } else { false } }
        #expect(legal != nil && done != nil && legal! < done!)
    }

    @Test func a_ticketed_van_pass_sends_cameraPassed_when_the_van_is_passed_not_at_the_ticket() throws {
        let road = TweakedRoad(base: StraightRoad(lengthMetres: 6000, cameras: [van]))
        var e = try vanEnforcer(road)
        let beforeVan = run(&e, road, Self.metres(700, 990), mph: 58)
        #expect(beforeVan.tickets.count == 1)
        #expect(passed(beforeVan, "v") == 0)
        let after = run(&e, road, Self.metres(990, 1100), mph: 58)
        #expect(passed(after, "v") == 1)
    }

    @Test func an_unseen_van_pass_sends_cameraPassed_but_no_legal_pass_and_no_ticket() throws {
        let road = TweakedRoad(base: StraightRoad(lengthMetres: 6000, cameras: [van]), sight: false)
        var e = try vanEnforcer(road)
        let events = run(&e, road, Self.metres(700, 1100), mph: 58)
        #expect(passed(events, "v") == 1)
        #expect(events.legalPasses.isEmpty)
        #expect(events.tickets.isEmpty)
    }

    @Test func leaving_the_carriageway_beside_the_van_and_returning_past_it_sends_one_cameraPassed() throws {
        let road = TweakedRoad(base: StraightRoad(lengthMetres: 6000, cameras: [van]), offBetween: 980...1020)
        var e = try vanEnforcer(road)
        let events = run(&e, road, Self.metres(700, 1100), mph: 50)
        #expect(passed(events, "v") == 1)
    }

    @Test func reversing_over_the_van_and_driving_forward_again_still_sends_one() throws {
        let road = TweakedRoad(base: StraightRoad(lengthMetres: 6000, cameras: [van]))
        var e = try vanEnforcer(road)
        let path = Self.metres(700, 1050) + Self.metres(1050, 980) + Self.metres(980, 1100)
        #expect(passed(run(&e, road, path, mph: 50), "v") == 1)
    }

    @Test func an_inactive_van_sends_nothing() throws {
        let other = vanCandidate("other", at: 3000)
        let road = TweakedRoad(base: StraightRoad(lengthMetres: 6000, cameras: [van, other]))
        var e = try CameraEnforcer(tuning: realTuning(), mphToMps: mphToMps, road: road,
                                   run: firstRunVan("v"))
        let events = run(&e, road, Self.metres(2800, 3200), mph: 50)
        #expect(passed(events, "other") == 0)
    }

    @Test func a_fixed_camera_sends_one_cameraPassed_after_the_outcome_whether_legal_or_ticketed() throws {
        let cam = fixedCamera(at: 1000)
        for (mph, outcome) in [(50.0, "legal"), (60.0, "ticket")] {
            let road = TweakedRoad(base: StraightRoad(lengthMetres: 6000, cameras: [cam]))
            var e = try makeEnforcer([cam])
            let events = run(&e, road, Self.metres(800, 1100), mph: mph)
            #expect(passed(events, "cam") == 1, "\(outcome)")
            let i = events.firstIndex { if case .cameraPassed = $0 { true } else { false } }!
            let j = events.firstIndex { if case .ticket = $0 { true } else if case .cameraPassedLegally = $0 { true } else { false } }!
            #expect(j < i, "\(outcome)")
        }
    }

    @Test func a_fixed_camera_pass_sends_one_even_when_the_player_reverses_back_over_the_line() throws {
        let cam = fixedCamera(at: 1000)
        let road = TweakedRoad(base: StraightRoad(lengthMetres: 6000, cameras: [cam]))
        var e = try makeEnforcer([cam])
        let path = Self.metres(800, 1020) + Self.metres(1020, 980) + Self.metres(980, 1100)
        #expect(passed(run(&e, road, path, mph: 50), "cam") == 1)
    }
}
