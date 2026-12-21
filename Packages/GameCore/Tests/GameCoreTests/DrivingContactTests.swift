// Owner: gameplay-engineer (T-023). GDD 4.1 R-DRV-2 (scrape), R-DRV-3 (crash), R-DRV-4 (wreck and respawn).
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import GameCore

@Suite struct DrivingContactTests {
    let tuning: CoreTuning
    init() throws { tuning = try emptyRoadTuning() }

    /// A parked box dead ahead of the player, overlapping the nose.
    func parkedAhead(of player: VehicleState) -> VehicleState {
        VehicleState(id: VehicleID(5), kind: .traffic(type: "hatchback"),
                     pose: Pose(position: player.pose.position + Vec3(0, 0, -3.5), yaw: 0), speedMps: 0, steerAngle: 0,
                     lane: nil, indicator: .none, lights: [], spinning: false, size: Vec3(4, 1.8, 1.5))
    }

    /// Runs one tick of contact at a relative speed and returns the simulation, the effects and the speed before.
    func hit(at speed: Double, mode: GameMode = .timeTrial) throws -> (Simulation, DriveEffects) {
        var sim = try runningSim(setup: driveSetup(mode: mode), tuning: tuning)
        sim.placePlayer(Pose(position: Vec3(0, 0, -200), yaw: 0), speedMps: speed)
        var fx = DriveEffects()
        let other = parkedAhead(of: sim.state.player)
        sim.driver.resolveContacts(&sim.state.player, others: [other], tick: sim.state.tick, fx: &fx)
        return (sim, fx)
    }

    @Test func r_drv_2_below_the_scrape_limit_is_a_scrape_with_no_penalty() throws {
        let limit = tuning.cars.contact.scrapeMaxRelativeSpeedMps
        let (sim, fx) = try hit(at: limit - 0.01)
        let contact = try #require(fx.events.contacts.first)
        #expect(contact.severity == .scrape)
        #expect(fx.penalties.isEmpty)
        #expect(fx.contactHappened)                      // chain and clean stretch break
        #expect(!sim.state.player.spinning)
        // The impulse took some speed (T-095) but a scrape is a glancing touch: the car keeps most of it.
        #expect(sim.state.player.speedMps > 0 && sim.state.player.speedMps < 0.9 * (limit - 0.01))
    }

    @Test func r_drv_3_between_the_limits_is_a_crash_that_keeps_a_fraction_of_the_speed_and_spins() throws {
        let c = tuning.cars.contact
        let speed = c.scrapeMaxRelativeSpeedMps + 0.01
        var (sim, fx) = try hit(at: speed)
        #expect(fx.events.contacts.first?.severity == .crash)
        // Closed form for a central head-on hit on a parked car: v' = (M - e m) / (M + m) v. The corner contact puts some of the
        // impulse into spin, so the car keeps at least that much, and a crash still costs it a good share of its speed.
        let h = sim.driver.stats.handling
        let central = (h.massKg - h.restitutionCar * h.trafficMassKg["hatchback"]!) / (h.massKg + h.trafficMassKg["hatchback"]!) * speed
        #expect(sim.state.player.speedMps > central - 0.05 && sim.state.player.speedMps < 0.9 * speed)
        #expect(sim.state.player.spinning)
        #expect(fx.penalties.map(\.reason) == [.crash])
        #expect(fx.penalties.first?.timeSeconds == tuning.scoring.penalties.crashTimePenaltySeconds)
        #expect(fx.crashes == 1)
        // Control comes back after controlLossSecondsOnCrash (cars.json: contact.impulseM2).
        let spinTicks = Int((sim.driver.stats.handling.controlLossSeconds * Double(sim.tickRate.hz)).rounded())
        sim.tick(.neutral, count: spinTicks - 2)
        #expect(sim.state.player.spinning)
        sim.tick(.neutral, count: 4)
        #expect(!sim.state.player.spinning)
    }

    @Test func a_glancing_hit_spins_the_car_less_than_a_head_on_one() throws {
        // The graze overlaps the box edge by 5 cm, so the contact normal is sideways and there is no closing speed to turn into spin.
        func yawRateAfterHit(sideOffset: Double) throws -> Double {
            var sim = try runningSim(setup: driveSetup(mode: .timeTrial), tuning: tuning)
            sim.placePlayer(Pose(position: Vec3(0, 0, -200), yaw: 0), speedMps: 12)
            var other = parkedAhead(of: sim.state.player)
            other.pose.position.x += sideOffset
            var fx = DriveEffects()
            sim.driver.resolveContacts(&sim.state.player, others: [other], tick: sim.state.tick, fx: &fx)
            return abs(sim.driver.dynamics.yawRate)
        }
        let headOn = try yawRateAfterHit(sideOffset: 0)
        let glancing = try yawRateAfterHit(sideOffset: 1.6)
        #expect(headOn > 0.5)
        #expect(glancing < 0.1 * headOn)
    }

    @Test func input_is_ignored_while_spinning() throws {
        var (sim, _) = try hit(at: tuning.cars.contact.scrapeMaxRelativeSpeedMps + 1)
        let before = sim.state.player.speedMps
        sim.tick(fullThrottle, count: 10)
        #expect(sim.state.player.speedMps <= before)       // gas does nothing during the spin
    }

    @Test func r_drv_4_at_the_wreck_limit_the_car_respawns_on_a_lane_centre_at_half_the_speed() throws {
        let c = tuning.cars.contact
        let speed = c.wreckMinRelativeSpeedMps + 0.01
        var (sim, fx) = try hit(at: speed)
        #expect(fx.events.contacts.first?.severity == .wreck)
        #expect(fx.penalties.first?.timeSeconds == tuning.scoring.penalties.wreckTimePenaltySeconds)
        #expect(fx.wrecks == 1)
        #expect(sim.state.player.speedMps == 0)
        #expect(sim.state.player.spinning)
        // Knock it off the lane centre so the respawn has to move it.
        sim.state.player.pose.position.x = 1.0
        var events: [GameEvent] = []
        var ticksToRespawn = 0
        while events.resets.isEmpty, ticksToRespawn < 600 {
            events += sim.tick(.neutral)
            ticksToRespawn += 1
        }
        let expected = Int((c.wreckRespawnDelaySeconds * 60).rounded())
        #expect(abs(ticksToRespawn - expected) <= 1)
        #expect(events.resets == [.wreck])
        let road = StraightRoad(lengthMetres: 20_000)
        #expect(sim.state.player.pose.position.x == road.laneCentreX(1))
        #expect(abs(sim.state.player.pose.yaw) < 1e-9)
        #expect(!sim.state.player.spinning)
        #expect(abs(sim.state.player.speedMps - speed * c.wreckRespawnSpeedFraction) < 0.2)
    }

    @Test func just_below_the_wreck_limit_is_still_a_crash() throws {
        let (_, fx) = try hit(at: tuning.cars.contact.wreckMinRelativeSpeedMps - 0.01)
        #expect(fx.events.contacts.first?.severity == .crash)
    }

    @Test func only_time_trial_adds_time_penalties() throws {
        let (_, fx) = try hit(at: tuning.cars.contact.scrapeMaxRelativeSpeedMps + 1, mode: .freeRoam)
        #expect(fx.events.contacts.first?.severity == .crash)
        #expect(fx.penalties.isEmpty)
    }

    @Test func a_second_contact_with_the_same_car_while_overlapping_is_not_a_new_contact() throws {
        var (sim, _) = try hit(at: 5)
        var fx = DriveEffects()
        sim.driver.resolveContacts(&sim.state.player, others: [parkedAhead(of: sim.state.player)], tick: 2, fx: &fx)
        #expect(fx.events.contacts.isEmpty)
    }

    @Test func the_player_is_pushed_out_of_the_car_it_hits() throws {
        let (sim, _) = try hit(at: 5)
        let gap = abs(sim.state.player.pose.position.z - (-203.5))
        #expect(gap >= (3.9 + 4) / 2 - 1e-6)
    }

    @Test func a_traffic_car_is_told_about_the_contact() throws {
        let (_, fx) = try hit(at: 12)
        #expect(fx.trafficContacts.count == 1)
        #expect(fx.trafficContacts.first?.vehicle == VehicleID(5))
        #expect(abs((fx.trafficContacts.first?.relativeSpeedMps ?? 0) - 12) < 1e-6)
    }
}
