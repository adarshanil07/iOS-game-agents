// Owner: gameplay-engineer (T-026). GDD 4.5 R-PTS-1...4 and 4.8: distance, speed bonus, clean stretch, finish, time cap.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import GameCore

@Suite struct ScoringPointsTests {
    let tuning: CoreTuning
    init() throws { tuning = try emptyRoadTuning() }

    /// Clean Licence on the fake road: no van candidates exist there, so vans are switched off.
    var noVans: CoreTuning {
        var t = tuning
        t.enforcement.mobileVan.modes = []
        return t
    }

    /// Moves the player `metres` along the route in one scoring tick.
    func advance(_ sim: inout Simulation, metres: Double, speed: Double = 10, events: [GameEvent] = []) -> [GameEvent] {
        sim.state.tick += 1
        sim.state.route.distanceAlongMetres += metres
        sim.state.player.speedMps = speed
        return sim.stepScoring(events: events)
    }

    @Test func r_pts_1_distance_pays_a_tenth_of_a_point_per_metre() throws {
        var sim = try runningSim(tuning: tuning)
        for _ in 0..<10 { _ = advance(&sim, metres: 10) }
        #expect(sim.state.score.points == 10)
    }

    @Test func r_pts_1_reversing_and_side_roads_score_nothing_and_ground_is_paid_once() throws {
        var sim = try runningSim(tuning: tuning)
        _ = advance(&sim, metres: 100)
        let paid = sim.state.score.points
        _ = advance(&sim, metres: -50)
        _ = advance(&sim, metres: 50)                     // back to ground already paid for
        #expect(sim.state.score.points == paid)
        sim.state.route.onSideRoad = true
        _ = advance(&sim, metres: 100)
        #expect(sim.state.score.points == paid)
    }

    @Test func clean_licence_pays_distance_at_its_own_rate() throws {
        var sim = try runningSim(setup: driveSetup(mode: .cleanLicence), tuning: noVans)
        _ = advance(&sim, metres: 100)
        #expect(sim.state.score.points == Int(100 * tuning.scoringRules.cleanLicence.distancePointsPerMetre))
    }

    @Test func r_pts_2_speed_bonus_pays_per_second_above_the_threshold_in_time_trial_only() throws {
        let fast = tuning.scoringRules.speedBonus.thresholdMps + 1
        var sim = try runningSim(tuning: tuning)
        var events: [GameEvent] = []
        for _ in 0..<120 { events += advance(&sim, metres: 0, speed: fast) }          // 2 s
        #expect(sim.state.score.points == Int(2 * tuning.scoringRules.speedBonus.pointsPerSecond))
        #expect(events.filter { $0 == .speedBonusStarted }.count == 1)
        #expect(advance(&sim, metres: 0, speed: 10).contains(.speedBonusEnded))
        var licence = try runningSim(setup: driveSetup(mode: .cleanLicence), tuning: noVans)
        for _ in 0..<120 { _ = advance(&licence, metres: 0, speed: fast) }
        #expect(licence.state.score.points == 0)
    }

    @Test func r_pts_3_every_500_metres_without_contact_pays_a_clean_stretch() throws {
        var sim = try runningSim(tuning: tuning)
        var events: [GameEvent] = []
        for _ in 0..<50 { events += advance(&sim, metres: 10) }
        #expect(events.filter { $0 == .cleanStretch(points: 100) }.count == 1)
        #expect(sim.state.score.points == 50 + 100)                  // distance + stretch
        #expect(sim.state.score.cleanStretchMetres < 1e-6)
    }

    @Test func r_pts_3_contact_restarts_the_stretch_from_zero() throws {
        var sim = try runningSim(tuning: tuning)
        for _ in 0..<30 { _ = advance(&sim, metres: 10) }
        #expect(sim.state.score.cleanStretchMetres == 300)
        sim.state.score.cleanStretchMetres = 0                      // what the driving step does on contact
        let touch = GameEvent.contact(.init(severity: .scrape, other: .barrier, relativeSpeedMps: 1, position: .zero))
        _ = advance(&sim, metres: 10, events: [touch])
        #expect(sim.state.score.cleanStretchMetres == 0)
        var events: [GameEvent] = []
        for _ in 0..<30 { events += advance(&sim, metres: 10) }       // 300 m since contact: no payout yet
        #expect(!events.contains(.cleanStretch(points: 100)))
    }

    @Test func r_pts_4_finishing_pays_the_section_points_and_ends_the_run() throws {
        var plausible = tuning
        plausible.modeRules.saveLimits.minPhysicalSeconds["t1s1"] = 1   // the fake section needs a minimum to be paid
        var sim = try runningSim(road: StraightRoad(lengthMetres: 500), tuning: plausible)
        sim.placePlayer(Pose(position: Vec3(0, 0, -450), yaw: 0), speedMps: 30)
        var events: [GameEvent] = []
        for _ in 0..<300 where sim.state.phase == .running { events += sim.tick(fullThrottle) }
        guard case .ended(.finished) = sim.state.phase else { Issue.record("phase \(sim.state.phase)"); return }
        let result = try #require(events.compactMap { if case .ended(let r) = $0 { r } else { nil } }.first)
        #expect(result.outcome == .finished)
        #expect(result.points >= tuning.scoringRules.sectionFinishPoints)
        #expect(result.coinsEarned >= tuning.economy.runPayout.finishCoinBonus)
        #expect(result.xpEarned >= tuning.progression.xp.xpForFinishingSection)
    }

    @Test func free_roam_has_no_finish_line() throws {
        var sim = try runningSim(road: StraightRoad(lengthMetres: 500), setup: driveSetup(mode: .freeRoam), tuning: tuning)
        sim.placePlayer(Pose(position: Vec3(0, 0, -480), yaw: 0), speedMps: 30)
        sim.tick(fullThrottle, count: 120)
        #expect(sim.state.phase == .running)
    }

    @Test func the_time_trial_cap_ends_the_run_out_of_time_with_points_paid_and_no_medal() throws {
        var capped = tuning
        capped.modeRules.medals.timeTrial["t1s1"] = .init(gold: 1, silver: 2, bronze: 3, timeCap: 10)
        var sim = try runningSim(setup: driveSetup(section: "t1s1"), tuning: capped)
        var events: [GameEvent] = []
        for _ in 0..<(60 * 14) where sim.state.phase == .running { events += sim.tick(fullThrottle) }
        guard case .ended(.outOfTime) = sim.state.phase else { Issue.record("phase \(sim.state.phase)"); return }
        let result = try #require(events.compactMap { if case .ended(let r) = $0 { r } else { nil } }.first)
        #expect(result.finalSeconds >= 10 && result.finalSeconds < 10.1)
        #expect(result.medal == nil)
        #expect(result.points > 0)
        #expect(result.coinsEarned == Int((Double(result.points) * tuning.economy.runPayout.coinsPerPoint).rounded(.down)))
    }

    @Test func the_cap_counts_time_penalties() throws {
        var capped = tuning
        capped.modeRules.medals.timeTrial["t1s1"] = .init(gold: 1, silver: 2, bronze: 3, timeCap: 10)
        var sim = try runningSim(setup: driveSetup(section: "t1s1"), tuning: capped)
        sim.state.penalties = [Penalty(reason: .crash, atTick: 0, timeSeconds: 9.5, coinFine: 0)]
        sim.tick(fullThrottle, count: 60)
        guard case .ended(.outOfTime) = sim.state.phase else { Issue.record("phase \(sim.state.phase)"); return }
    }

    @Test func time_penalties_and_fines_never_count_below_zero() throws {
        var sim = try runningSim(tuning: tuning)
        sim.state.drivenSeconds = 100
        sim.state.penalties = [Penalty(reason: .reset, atTick: 1, timeSeconds: 5, coinFine: 0),
                               Penalty(reason: .crash, atTick: 2, timeSeconds: -50, coinFine: -999)]
        #expect(sim.finalSeconds == 105)
        #expect(sim.makeResult(.finished).finalSeconds == 105)
    }

    @Test func a_ticket_in_time_trial_adds_its_time_and_fine_once() throws {
        // Tickets come from the enforcer with the per-mode effect; the result sums them (T-023 records, T-026 counts once).
        var plausible = tuning
        plausible.modeRules.saveLimits.minPhysicalSeconds["t1s1"] = 1
        var sim = try runningSim(tuning: plausible)
        sim.state.drivenSeconds = 60
        let ticket = Penalty(reason: .ticket(CameraID("cam"), .speeding), atTick: 5, timeSeconds: 5, coinFine: 100)
        sim.state.penalties = [ticket]
        sim.state.score.points = 2000
        let result = sim.makeResult(.finished)
        #expect(result.finalSeconds == 65)
        #expect(result.coinsEarned == 200 + 200 - 100)
    }

    @Test func quitting_pays_nothing_and_scores_no_points() throws {
        var sim = try runningSim(tuning: tuning)
        sim.state.score.points = 5000
        let events = sim.quit()
        guard case .ended(let result)? = events.first else { Issue.record("no result"); return }
        #expect(result.outcome == .quit && result.points == 0 && result.coinsEarned == 0 && result.xpEarned == 0)
    }

    @Test func a_reset_that_jumps_forward_pays_no_distance_for_the_jump() throws {
        var sim = try runningSim(tuning: tuning)
        _ = advance(&sim, metres: 10)
        let paid = sim.state.score.points
        _ = advance(&sim, metres: 500, events: [.playerReset(.wrongWay)])
        #expect(sim.state.score.points == paid)
    }

    @Test func a_contact_this_tick_blocks_clean_stretch_progress() throws {
        var sim = try runningSim(tuning: tuning)
        sim.contactThisTick = true
        _ = advance(&sim, metres: 50)
        #expect(sim.state.score.cleanStretchMetres == 0)
    }
}
