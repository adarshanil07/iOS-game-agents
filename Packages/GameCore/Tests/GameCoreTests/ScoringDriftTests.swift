// Owner: gameplay-engineer (T-103). Drift scoring, near-miss once, kerb and verge penalties.
import Foundation
import Testing
import CoreContracts
@testable import GameCore

@Suite struct ScoringDriftTests {
    let tuning: CoreTuning
    init() throws { tuning = try emptyRoadTuning() }

    func dynamics(drifting: Bool, slipDeg: Double = 20, front: RoadSurfaceKind = .asphalt, rear: RoadSurfaceKind = .asphalt,
                  wheels: VehicleDynamicsState.WheelSurfaces? = nil) -> VehicleDynamicsState {
        var d = VehicleDynamicsState.atRest
        d.isDrifting = drifting
        d.slipAngleRear = slipDeg * Double.pi / 180
        d.surfaceFront = front; d.surfaceRear = rear; d.wheelSurfaces = wheels
        return d
    }

    /// One scoring tick with the car at `speed` (no distance covered, so only drift and penalties score).
    func tick(_ sim: inout Simulation, _ d: VehicleDynamicsState, speed: Double = 25, events: [GameEvent] = []) -> [GameEvent] {
        sim.state.tick += 1
        sim.state.player.speedMps = speed
        sim.state.player.dynamics = d
        return sim.stepScoring(events: events)
    }

    func ends(_ events: [GameEvent]) -> [GameEvent.DriftEnd] { events.compactMap { if case .driftEnded(let e) = $0 { e } else { nil } } }
    func count(_ events: [GameEvent], _ match: GameEvent) -> Int { events.filter { $0 == match }.count }

    @Test func a_drift_is_scored_and_banked_when_the_slide_ends() throws {
        var sim = try runningSim(tuning: tuning)
        var events: [GameEvent] = []
        for _ in 0..<120 { events += tick(&sim, dynamics(drifting: true)) }            // 2 s at reference angle and speed
        #expect(count(events, .driftStarted) == 1)
        #expect(sim.state.score.drift?.points == 60)                                    // 30 points/s (GDD 12.5.1)
        #expect(sim.state.score.points == 0)                                            // not banked yet
        let end = tick(&sim, dynamics(drifting: false))
        let banked = try #require(ends(end).first)
        #expect(banked.outcome == .banked)
        #expect(banked.score.points == 60)
        #expect(sim.state.score.points == 60)
        #expect(sim.state.score.drift == nil)
    }

    @Test func gdd_vector_4_s_at_35_degrees_and_30_mps_banks_252() throws {
        var sim = try runningSim(tuning: tuning)
        for _ in 0..<240 { _ = tick(&sim, dynamics(drifting: true, slipDeg: 35), speed: 30) }
        let banked = try #require(ends(tick(&sim, dynamics(drifting: false), speed: 30)).first)
        #expect(banked.outcome == .banked)
        #expect(banked.score.points == 252)
        #expect(sim.state.score.points == 252)
    }

    @Test func gdd_vector_a_0_7_s_flick_banks_nothing() throws {
        var sim = try runningSim(tuning: tuning)
        for _ in 0..<42 { _ = tick(&sim, dynamics(drifting: true, slipDeg: 40), speed: 37.5) }     // 0.7 s at the top rate
        #expect(ends(tick(&sim, dynamics(drifting: false))).first?.score.points == 0)
        #expect(sim.state.score.drift == nil)
    }

    @Test func gdd_vector_weaving_earns_about_11_points_per_second() throws {
        var sim = try runningSim(tuning: tuning)
        for _ in 0..<120 { _ = tick(&sim, dynamics(drifting: true, slipDeg: 10), speed: 18.5) }    // a weave: low angle, bleeding speed
        _ = tick(&sim, dynamics(drifting: false))
        let perSecond = Double(sim.state.score.points) / 2
        #expect(perSecond >= 10 && perSecond <= 12)
    }

    @Test func a_drift_lost_by_a_spin_cannot_restart_until_the_lockout_ends() throws {
        var sim = try runningSim(tuning: tuning)
        for _ in 0..<60 { _ = tick(&sim, dynamics(drifting: true)) }
        #expect(ends(tick(&sim, dynamics(drifting: true, slipDeg: 90))).first?.outcome == .lost)
        var events: [GameEvent] = []
        let lockoutTicks = Int(DriftRules.lostLockoutSeconds * Double(sim.tickRate.hz)) - 2
        for _ in 0..<lockoutTicks { events += tick(&sim, dynamics(drifting: true)) }
        #expect(count(events, .driftStarted) == 0 && sim.state.score.drift == nil)
        for _ in 0..<4 { events += tick(&sim, dynamics(drifting: true)) }
        #expect(count(events, .driftStarted) == 1)
    }

    @Test func quitting_mid_drift_closes_it_as_lost() throws {
        var sim = try runningSim(tuning: tuning)
        for _ in 0..<120 { _ = tick(&sim, dynamics(drifting: true)) }
        let events = sim.quit()
        #expect(ends(events).first?.outcome == .lost)
        let driftIndex = try #require(events.firstIndex { if case .driftEnded = $0 { true } else { false } })
        let endedIndex = try #require(events.firstIndex { if case .ended = $0 { true } else { false } })
        #expect(driftIndex < endedIndex)
        #expect(sim.state.score.drift == nil && sim.scorer.drift == nil)
        #expect(sim.state.score.points == 0)
    }

    @Test func a_crash_during_a_drift_loses_it() throws {
        var sim = try runningSim(tuning: tuning)
        for _ in 0..<120 { _ = tick(&sim, dynamics(drifting: true)) }
        let contact = GameEvent.contact(.init(severity: .crash, other: .barrier, relativeSpeedMps: 12, position: Vec3(0, 0, 0)))
        let events = tick(&sim, dynamics(drifting: true), events: [contact])
        let lost = try #require(ends(events).first)
        #expect(lost.outcome == .lost)
        #expect(lost.score.points == 60)
        #expect(sim.state.score.points == 0)
        #expect(count(events, .driftStarted) == 0)                                      // no restart on the crash tick
    }

    @Test func a_spin_past_the_limit_loses_the_drift_and_a_twitch_banks_nothing() throws {
        var sim = try runningSim(tuning: tuning)
        for _ in 0..<60 { _ = tick(&sim, dynamics(drifting: true)) }
        #expect(ends(tick(&sim, dynamics(drifting: true, slipDeg: 90))).first?.outcome == .lost)
        for _ in 0..<40 { _ = tick(&sim, dynamics(drifting: false)) }                   // past the lockout
        for _ in 0..<10 { _ = tick(&sim, dynamics(drifting: true)) }
        #expect(ends(tick(&sim, dynamics(drifting: false))).first?.score.points == 0)
        #expect(sim.state.score.points == 0)
    }

    @Test func a_drift_open_at_the_finish_is_banked_before_ended() throws {
        var sim = try runningSim(tuning: tuning)
        for _ in 0..<120 { _ = tick(&sim, dynamics(drifting: true)) }
        sim.state.route.distanceAlongMetres = sim.state.route.totalMetres
        let events = tick(&sim, dynamics(drifting: true))
        let driftIndex = try #require(events.firstIndex { if case .driftEnded = $0 { true } else { false } })
        let endedIndex = try #require(events.firstIndex { if case .ended = $0 { true } else { false } })
        #expect(driftIndex < endedIndex)
        #expect(ends(events).first?.outcome == .banked)
    }

    @Test func a_driftless_run_never_emits_drift_events_or_state() throws {
        var sim = try runningSim(tuning: tuning)
        var events: [GameEvent] = []
        for _ in 0..<60 { events += tick(&sim, dynamics(drifting: false, slipDeg: 3)) }
        #expect(count(events, .driftStarted) == 0 && ends(events).isEmpty)
        #expect(sim.state.score.drift == nil)
    }

    @Test func a_near_miss_is_scored_once() throws {
        var sim = try runningSim(tuning: tuning)
        let player = sim.state.player
        var other = VehicleState(id: VehicleID(9), kind: .traffic(type: "hatchback"), pose: player.pose, speedMps: 0, steerAngle: 0,
                                 lane: nil, indicator: .none, lights: [], spinning: false, size: Vec3(4, 1.8, 1.5))
        other.pose.position.x += player.size.y / 2 + other.size.y / 2 + 0.5
        other.pose.position.z -= 12
        sim.state.vehicles = [other]
        var events: [GameEvent] = []
        for _ in 0..<120 {
            sim.state.tick += 1
            sim.state.player.speedMps = 30
            sim.state.player.pose.position.z -= 30 * sim.tickRate.dt
            events += sim.stepScoring(events: [])
        }
        #expect(events.filter { if case .nearMiss = $0 { true } else { false } }.count == 1)
        #expect(sim.state.score.nearMisses == 1)
    }

    @Test func a_kerb_strike_costs_points_once_per_wheel_and_emits_the_event() throws {
        var sim = try runningSim(tuning: tuning)
        sim.scorer.total = 100
        let kerb = VehicleDynamicsState.WheelSurfaces(frontLeft: .kerb, frontRight: .asphalt, rearLeft: .asphalt, rearRight: .asphalt)
        let on = dynamics(drifting: false, front: .kerb, wheels: kerb)
        let first = tick(&sim, on)
        let strikes = first.compactMap { if case .kerbStrike(let k) = $0 { k } else { nil } }
        #expect(strikes.map(\.wheel) == [.frontLeft])
        #expect(sim.state.score.points == 85)                                           // 15 per wheel (GDD 12.5.1)
        _ = tick(&sim, on)                                                              // still on the kerb: no second strike
        #expect(sim.state.score.points == 85)
        _ = tick(&sim, dynamics(drifting: false))
        #expect(tick(&sim, on).contains { if case .kerbStrike = $0 { true } else { false } })
        #expect(sim.state.score.points == 70)
    }

    @Test func grass_costs_points_per_second_and_stops_the_clean_stretch() throws {
        var sim = try runningSim(tuning: tuning)
        sim.scorer.total = 100
        sim.state.score.cleanStretchMetres = 200
        for _ in 0..<60 { _ = tick(&sim, dynamics(drifting: false, front: .verge, rear: .verge)) }     // 1 s
        #expect(sim.state.score.points == 80)                                           // 20 per second
        #expect(sim.state.score.cleanStretchMetres == 0)
        _ = tick(&sim, dynamics(drifting: false))
        #expect(sim.state.score.points == 80)
    }

    @Test func penalties_never_take_the_score_below_zero() throws {
        var sim = try runningSim(tuning: tuning)
        for _ in 0..<120 { _ = tick(&sim, dynamics(drifting: false, front: .gravel, rear: .gravel)) }
        #expect(sim.state.score.points == 0)
    }
}
