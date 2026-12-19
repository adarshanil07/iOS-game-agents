// Owner: gameplay-engineer (T-025). Mobile camera van, GDD 4.6.1.
import Testing
import CoreContracts
import CoreTestSupport
@testable import Enforcement

@Suite struct MobileVanTests {
    /// Enforcer whose van is the candidate `index` (first-run placement is the simplest way to pin it).
    func enforcer(vanAt vans: [CameraData] = r1s1Vans) throws -> CameraEnforcer {
        try makeEnforcer(vans, run: trialRun(firstRun: true))
    }

    // MARK: Detection (GDD 4.6.1 tests)

    @Test func over_tolerance_100_m_before_the_van_gives_one_ticket() throws {
        var e = try enforcer()
        var rng = SeededGenerator.stream(.enforcement, seed: 1)
        let events = drive(&e, cameras: r1s1Vans, from: 800, to: 960, mph: 58, rng: &rng)
        #expect(e.activeVans == [CameraID("r1s1_van1")])
        #expect(events.tickets.count == 1)
        #expect(events.flashes == [CameraID("r1s1_van1")])
    }

    @Test func at_56_mph_through_the_whole_zone_gives_no_ticket() throws {
        var e = try enforcer()
        var rng = SeededGenerator.stream(.enforcement, seed: 1)
        let events = drive(&e, cameras: r1s1Vans, from: 600, to: 1100, mph: 56, rng: &rng)
        #expect(events.tickets.isEmpty)
        #expect(events.flashes.isEmpty)
        #expect(events.legalPasses == [CameraID("r1s1_van1")])
    }

    @Test func speeding_only_outside_the_detection_range_gives_no_ticket() throws {
        var e = try enforcer()
        var rng = SeededGenerator.stream(.enforcement, seed: 1)
        let range = try realTuning().mobileVan.detectionRangeMetres
        // Fast until 1 m short of the zone start (van at 930, zone from 930 - range), then legal.
        var events = drive(&e, cameras: r1s1Vans, from: 700, to: 930 - range - 1, mph: 58, rng: &rng)
        events += drive(&e, cameras: r1s1Vans, from: 930 - range - 1, to: 1000, mph: 56, rng: &rng)
        #expect(events.tickets.isEmpty)
    }

    @Test func a_bus_between_van_and_player_blocks_the_sight_line() throws {
        var e = try enforcer()
        var rng = SeededGenerator.stream(.enforcement, seed: 1)
        let road = StraightRoad(lengthMetres: 6000, cameras: r1s1Vans)
        // The van is at x = -8, the player at x = 0. A bus (3 m tall) stays between them.
        let bus = VehicleState(id: VehicleID(3), kind: .traffic(type: "bus"), pose: Pose(position: Vec3(-4, 0, -860), yaw: 0),
                               speedMps: 0, steerAngle: 0, lane: nil, indicator: .none, lights: [], spinning: false,
                               size: Vec3(12, 2.5, 3.0))
        var events: [GameEvent] = []
        var z = 800.0
        while z < 930 {
            let previous = testPlayer(at: Vec3(0, 0, -z), speedMps: 58 * mphToMps)
            z += 1
            // The bus keeps to the midpoint of the player-to-van line, so it blocks the sight line all through the zone.
            let mid = (z + 930) / 2
            var b = bus
            b.pose.position = Vec3(-4, 0, -mid)
            e.updateTraffic([b])
            var world = testTick(road: road, player: testPlayer(at: Vec3(0, 0, -z), speedMps: 58 * mphToMps))
            world.previousPlayer = previous
            events += e.step(world, police: [], rng: &rng)
        }
        #expect(events.tickets.isEmpty)
        // Same drive without the bus tickets.
        var clear = try enforcer()
        let free = drive(&clear, cameras: r1s1Vans, from: 800, to: 930, mph: 58, rng: &rng)
        #expect(free.tickets.count == 1)
    }

    @Test func a_low_car_between_van_and_player_does_not_block_the_sight_line() throws {
        var e = try enforcer()
        var rng = SeededGenerator.stream(.enforcement, seed: 1)
        let road = StraightRoad(lengthMetres: 6000, cameras: r1s1Vans)
        var events: [GameEvent] = []
        var z = 800.0
        while z < 930 {
            let previous = testPlayer(at: Vec3(0, 0, -z), speedMps: 58 * mphToMps)
            z += 1
            let hatch = VehicleState(id: VehicleID(4), kind: .traffic(type: "hatchback"),
                                     pose: Pose(position: Vec3(-4, 0, -(z + 930) / 2), yaw: 0), speedMps: 0, steerAngle: 0,
                                     lane: nil, indicator: .none, lights: [], spinning: false, size: Vec3(4, 1.8, 1.5))
            e.updateTraffic([hatch])
            var world = testTick(road: road, player: testPlayer(at: Vec3(0, 0, -z), speedMps: 58 * mphToMps))
            world.previousPlayer = previous
            events += e.step(world, police: [], rng: &rng)
        }
        #expect(events.tickets.count == 1)
    }

    @Test func the_van_warns_like_a_fixed_camera() throws {
        var e = try enforcer()
        var rng = SeededGenerator.stream(.enforcement, seed: 1)
        let events = drive(&e, cameras: r1s1Vans, from: 500, to: 900, mph: 40, rng: &rng)
        let tuning = try realTuning()
        #expect(events.warnings.allSatisfy { $0.type == .mobileVan && $0.distanceMetres <= tuning.warning.hudWarningDistanceMetres })
        #expect(!events.warnings.isEmpty)
        #expect(events.beeps == tuning.warning.beepAtDistancesMetres)
    }

    @Test func only_the_picked_van_enforces_not_the_other_candidates() throws {
        var e = try enforcer()    // first run: van1 at 930
        var rng = SeededGenerator.stream(.enforcement, seed: 1)
        let events = drive(&e, cameras: r1s1Vans, from: 1500, to: 2400, mph: 80, rng: &rng)   // through van2's zone
        #expect(events.isEmpty)
    }

    // MARK: Placement

    @Test func the_spot_is_drawn_from_the_van_seed_xor_salt_by_index() throws {
        let tuning = try realTuning()
        for seed in [1, 2, 3, 99, 12345] as [UInt64] {
            var g = SeededGenerator(seed: seed ^ tuning.mobileVan.placementSeedSalt)
            let expected = r1s1Vans[Int(g.nextUnitDouble() * Double(r1s1Vans.count))].id
            let e = try makeEnforcer(r1s1Vans, run: trialRun(vanSeed: seed))
            #expect(e.activeVans == [expected])
        }
    }

    @Test func different_van_seeds_move_the_van_and_the_same_seed_repeats() throws {
        let spots = try (UInt64(1)...40).map { try makeEnforcer(r1s1Vans, run: trialRun(vanSeed: $0)).activeVans[0] }
        #expect(Set(spots).count == r1s1Vans.count)
        let again = try makeEnforcer(r1s1Vans, run: trialRun(vanSeed: 7)).activeVans
        #expect(again == (try makeEnforcer(r1s1Vans, run: trialRun(vanSeed: 7)).activeVans))
    }

    @Test func the_van_seed_never_touches_the_traffic_random_stream() throws {
        // Two runs with the same traffic seed and different van seeds: the enforcer draws nothing from the
        // passed generator, so every later traffic draw is identical.
        var rngA = SeededGenerator.stream(.traffic, seed: 77)
        var rngB = rngA
        var a = try makeEnforcer(r1s1Vans, run: trialRun(vanSeed: 1))
        var b = try makeEnforcer(r1s1Vans, run: trialRun(vanSeed: 2))
        #expect(a.activeVans != b.activeVans)
        drive(&a, cameras: r1s1Vans, from: 0, to: 4000, mph: 60, rng: &rngA)
        drive(&b, cameras: r1s1Vans, from: 0, to: 4000, mph: 60, rng: &rngB)
        var fresh = SeededGenerator.stream(.traffic, seed: 77)
        #expect(rngA == fresh)
        #expect(rngB == fresh)
        #expect(fresh.next() == rngA.next())
    }

    @Test func first_run_is_locked_to_the_first_run_candidate_whatever_the_seed() throws {
        for seed in [1, 2, 3, 4, 5, 6] as [UInt64] {
            let e = try makeEnforcer(r1s1Vans, run: trialRun(vanSeed: seed, firstRun: true))
            #expect(e.activeVans == [CameraID("r1s1_van1")])
        }
    }

    @Test func first_run_with_an_unknown_candidate_fails_closed() throws {
        let run = VanRunInfo(mode: .timeTrial, sections: [SectionID("r1s1")], vanSeed: 1, firstRun: true,
                             firstRunCandidate: CameraID("nope"))
        #expect(throws: DataError.self) { try makeEnforcer(r1s1Vans, run: run) }
    }

    @Test func time_trial_places_exactly_one_van_only_on_listed_sections() throws {
        #expect(try makeEnforcer(r1s1Vans, run: trialRun()).activeVans.count == 1)
        #expect(try makeEnforcer(r1s1Vans, run: trialRun(sections: [SectionID("r2s1")])).activeVans.isEmpty)
        #expect(try makeEnforcer(r1s1Vans, run: trialRun(mode: .shakeTheTail)).activeVans.isEmpty)
        #expect(try makeEnforcer(r1s1Vans, run: trialRun(mode: .freeRoam)).activeVans.isEmpty)
    }

    @Test func an_enabled_time_trial_section_without_candidates_fails_closed() throws {
        #expect(throws: DataError.self) { try makeEnforcer([], run: trialRun()) }
    }

    @Test func clean_licence_places_the_tuned_number_of_vans_at_least_min_spacing_apart() throws {
        let tuning = try realTuning()
        for seed in 1...30 as ClosedRange<UInt64> {
            let e = try makeEnforcer(r1s1Vans, run: trialRun(vanSeed: seed, mode: .cleanLicence))
            #expect(e.activeVans.count == tuning.mobileVan.vansPerSection)
            let dist = e.activeVans.map { id in r1s1Vans.first { $0.id == id }!.triggerDistance }
            #expect(abs(dist[0] - dist[1]) >= tuning.mobileVan.minSpacingMetres)
        }
    }
}
