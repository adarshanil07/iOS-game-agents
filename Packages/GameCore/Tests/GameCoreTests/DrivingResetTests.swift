// Owner: gameplay-engineer (T-023). GDD 4.1 R-DRV-5 (wrong way) and R-DRV-6 (stuck, Reset button).
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import GameCore

@Suite struct DrivingResetTests {
    let tuning: CoreTuning
    init() throws { tuning = try emptyRoadTuning() }

    func ticks(_ seconds: Double) -> Int { Int((seconds * 60).rounded()) }

    @Test func r_drv_5_wrong_way_prompts_after_three_seconds_then_resets_after_six() throws {
        let w = tuning.world.wrongWay
        var sim = try runningSim(tuning: tuning)
        sim.placePlayer(Pose(position: Vec3(0, 0, -500), yaw: DMath.pi), speedMps: 3)   // facing south on a northbound road
        var promptTick: Int?
        var resetTick: Int?
        var events: [GameEvent] = []
        for t in 1...ticks(w.autoResetAfterSeconds + 1) {
            let e = sim.tick(.neutral)
            events += e
            if promptTick == nil, e.contains(.wrongWayPrompt) { promptTick = t }
            if resetTick == nil, !e.resets.isEmpty { resetTick = t }
            if t == ticks(w.promptAfterSeconds) - 5 {
                #expect(!sim.state.prompts.wrongWay)
                #expect(sim.state.route.wrongWay)             // the heading is wrong from the first tick
            }
        }
        #expect(abs((promptTick ?? 0) - ticks(w.promptAfterSeconds)) <= 1)
        #expect(abs((resetTick ?? 0) - ticks(w.autoResetAfterSeconds)) <= 1)
        #expect(events.resets == [.wrongWay])
        // Reset: lane centre, route direction, speed 0, a time penalty in Time Trial; the prompt is gone.
        #expect(abs(sim.state.player.pose.yaw) < 1e-9)
        #expect(sim.state.player.speedMps == 0)
        #expect(!sim.state.prompts.wrongWay)
        #expect(sim.state.penalties.map(\.reason) == [.reset])
        #expect(sim.state.penalties.first?.timeSeconds == tuning.scoring.penalties.resetTimePenaltySeconds)
    }

    @Test func driving_the_right_way_never_prompts() throws {
        var sim = try runningSim(tuning: tuning)
        let events = sim.tick(fullThrottle, count: 600)
        #expect(!events.contains(.wrongWayPrompt))
        #expect(!sim.state.route.wrongWay)
    }

    @Test func the_heading_error_limit_is_120_degrees() throws {
        var sim = try runningSim(tuning: tuning)
        let limit = tuning.world.wrongWay.headingErrorDegrees * DMath.pi / 180
        sim.placePlayer(Pose(position: Vec3(0, 0, -500), yaw: limit - 0.05), speedMps: 1.5)
        sim.tick(.neutral)
        #expect(!sim.state.route.wrongWay)
        sim.placePlayer(Pose(position: Vec3(0, 0, -500), yaw: limit + 0.05), speedMps: 1.5)
        sim.tick(.neutral)
        #expect(sim.state.route.wrongWay)
    }

    @Test func r_drv_6_stopped_for_three_seconds_offers_reset_and_the_button_resets() throws {
        let s = tuning.world.stuck
        var sim = try runningSim(tuning: tuning)
        sim.placePlayer(Pose(position: Vec3(0.5, 0, -800), yaw: 0.3), speedMps: 0)
        let early = sim.tick(.neutral, count: ticks(s.secondsBeforeResetOffer) - 3)
        #expect(!sim.state.prompts.resetOffered)
        #expect(!early.contains(.resetOffered))
        let late = sim.tick(.neutral, count: 6)
        #expect(late.contains(.resetOffered))
        #expect(sim.state.prompts.resetOffered)
        // Tap Reset: nearest lane centre (lane 1 is at x = 0), route direction, penalty.
        let tap = sim.tick(PlayerInput(steerQ: 0, throttleQ: 0, brakeQ: 0, buttons: .reset))
        #expect(tap.resets == [.playerRequested])
        #expect(sim.state.player.pose.position.x == StraightRoad().laneCentreX(1))
        #expect(abs(sim.state.player.pose.yaw) < 1e-9)
        #expect(!sim.state.prompts.resetOffered)
        #expect(sim.state.penalties.map(\.reason) == [.reset])
    }

    @Test func moving_above_the_stuck_speed_never_offers_reset() throws {
        var sim = try runningSim(tuning: tuning)
        sim.placePlayer(Pose(position: Vec3(0, 0, -800), yaw: 0), speedMps: tuning.world.stuck.maxSpeedMps + 0.5)
        let events = sim.tick(.neutral, count: 60 * 6)       // no coast drag: the car keeps its speed
        #expect(!events.contains(.resetOffered))
    }

    @Test func resets_cost_nothing_outside_time_trial() throws {
        var sim = try runningSim(setup: driveSetup(mode: .freeRoam), tuning: tuning)
        sim.tick(PlayerInput(steerQ: 0, throttleQ: 0, brakeQ: 0, buttons: .reset))
        #expect(sim.state.penalties.isEmpty)
    }
}
