// Owner: gameplay-engineer (T-026). GDD 4.4 R-NM-1...3: near misses and chains.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import GameCore

@Suite struct ScoringNearMissTests {
    let tuning: CoreTuning
    init() throws { tuning = try emptyRoadTuning() }

    func traffic(_ type: String = "hatchback", id: UInt32 = 9, x: Double, z: Double) -> VehicleState {
        VehicleState(id: VehicleID(id), kind: .traffic(type: type), pose: Pose(position: Vec3(x, 0, z), yaw: 0), speedMps: 0,
                     steerAngle: 0, lane: nil, indicator: .none, lights: [], spinning: false, size: Vec3(4, 1.8, 1.5))
    }

    /// Drives the player past a parked vehicle at `speed` with `gap` metres between the boxes; returns the events.
    func pass(_ sim: inout Simulation, vehicle: VehicleState, gap: Double, speed: Double,
              contact: GameEvent? = nil) -> [GameEvent] {
        let player = sim.state.player
        var other = vehicle
        other.pose.position.x = player.pose.position.x + player.size.y / 2 + other.size.y / 2 + gap
        other.pose.position.z = player.pose.position.z - 12
        sim.state.vehicles = [other]
        sim.state.player.speedMps = speed
        var events: [GameEvent] = []
        for _ in 0..<120 {
            sim.state.tick += 1
            sim.state.player.pose.position.z -= speed * sim.tickRate.dt
            sim.state.route.distanceAlongMetres += speed * sim.tickRate.dt
            sim.state.drivenSeconds += sim.tickRate.dt
            events += sim.stepScoring(events: contact.map { [$0] } ?? [])
        }
        return events
    }

    func nearMisses(_ events: [GameEvent]) -> [GameEvent.NearMiss] {
        events.compactMap { if case .nearMiss(let n) = $0 { n } else { nil } }
    }

    func chained(_ chain: Int) throws -> Simulation {
        var sim = try runningSim(tuning: tuning)
        sim.state.score.chain = chain - 1
        sim.state.score.chainSecondsLeft = 2
        return sim
    }

    @Test func gdd_worked_example_chain_5_gap_0_6_at_33_mps_scores_225() throws {
        let rules = tuning.scoringRules
        let multiplier = NearMissScoring.multiplier(chain: 5, rules: rules.chain)
        #expect(multiplier == 2.0)
        #expect(NearMissScoring.points(gapMetres: 0.6, playerSpeedMps: 33, kind: .traffic(type: "hatchback"),
                                       chainMultiplier: multiplier, rules: rules) == 225)
        // And through the simulation: a fifth near miss in a live chain.
        var sim = try chained(5)
        let hit = nearMisses(pass(&sim, vehicle: traffic(x: 0, z: 0), gap: 0.6, speed: 33))
        #expect(hit.count == 1)
        #expect(hit.first?.points == 225)
        #expect(hit.first?.chain == 5)
        #expect(sim.state.score.points >= 225)
    }

    @Test func a_near_miss_pays_once_per_vehicle_per_pass() throws {
        var sim = try runningSim(tuning: tuning)
        let hits = nearMisses(pass(&sim, vehicle: traffic(x: 0, z: 0), gap: 0.5, speed: 30))
        #expect(hits.count == 1)
        #expect(sim.state.score.nearMisses == 1 && sim.stats.nearMisses == 1)
    }

    @Test func two_vehicles_pay_two_near_misses_and_grow_the_chain() throws {
        var sim = try runningSim(tuning: tuning)
        let player = sim.state.player.pose.position
        var a = traffic(id: 8, x: player.x + 2.4, z: player.z - 12)
        a.size = Vec3(4, 1.8, 1.5)
        let b = traffic(id: 9, x: player.x - 2.4, z: player.z - 12 - 30)
        sim.state.vehicles = [a, b]
        sim.state.player.speedMps = 30
        var events: [GameEvent] = []
        for _ in 0..<240 {
            sim.state.tick += 1
            sim.state.player.pose.position.z -= 30 * sim.tickRate.dt
            events += sim.stepScoring(events: [])
        }
        let hits = nearMisses(events)
        #expect(hits.map(\.vehicle) == [VehicleID(8), VehicleID(9)])
        #expect(hits.map(\.chain) == [1, 2])
        #expect(hits.last?.multiplier == 1.25)
    }

    @Test func no_near_miss_when_the_gap_is_over_one_metre_or_the_car_is_too_slow() throws {
        var sim = try runningSim(tuning: tuning)
        #expect(nearMisses(pass(&sim, vehicle: traffic(x: 0, z: 0), gap: 1.2, speed: 30)).isEmpty)
        var slow = try runningSim(tuning: tuning)
        #expect(nearMisses(pass(&slow, vehicle: traffic(x: 0, z: 0), gap: 0.5,
                                speed: tuning.scoringRules.nearMiss.minPlayerSpeedMps - 1)).isEmpty)
    }

    @Test func no_near_miss_after_contact_with_that_vehicle() throws {
        var sim = try runningSim(tuning: tuning)
        let touch = GameEvent.contact(.init(severity: .scrape, other: .vehicle(VehicleID(9)), relativeSpeedMps: 1,
                                            position: .zero))
        #expect(nearMisses(pass(&sim, vehicle: traffic(x: 0, z: 0), gap: 0.5, speed: 30, contact: touch)).isEmpty)
        var overlapping = try runningSim(tuning: tuning)
        #expect(nearMisses(pass(&overlapping, vehicle: traffic(x: 0, z: 0), gap: -0.3, speed: 30)).isEmpty)
    }

    @Test func police_cars_and_buses_pay_more() throws {
        let rules = tuning.scoringRules
        let base = NearMissScoring.points(gapMetres: 0.6, playerSpeedMps: 33, kind: .traffic(type: "hatchback"), chainMultiplier: 1, rules: rules)
        let police = NearMissScoring.points(gapMetres: 0.6, playerSpeedMps: 33, kind: .police(marked: true), chainMultiplier: 1, rules: rules)
        let bus = NearMissScoring.points(gapMetres: 0.6, playerSpeedMps: 33, kind: .traffic(type: "bus"), chainMultiplier: 1, rules: rules)
        #expect(base == 112)            // 50 x 1.5 x 1.5 = 112.5, rounded down
        #expect(police == 225)
        #expect(bus == 168)             // 112.5 x 1.5 = 168.75
    }

    @Test func the_chain_multiplier_is_capped_and_closer_gaps_score_more() throws {
        let rules = tuning.scoringRules
        #expect(NearMissScoring.multiplier(chain: 1, rules: rules.chain) == 1)
        #expect(NearMissScoring.multiplier(chain: 100, rules: rules.chain) == rules.chain.multiplierMax)
        let close = NearMissScoring.points(gapMetres: 0.2, playerSpeedMps: 25, kind: .traffic(type: "van"), chainMultiplier: 1, rules: rules)
        let far = NearMissScoring.points(gapMetres: 1.0, playerSpeedMps: 25, kind: .traffic(type: "van"), chainMultiplier: 1, rules: rules)
        #expect(close > far)
    }

    @Test func the_chain_breaks_when_the_window_expires() throws {
        var sim = try runningSim(tuning: tuning)
        var events: [GameEvent] = []
        sim.state.score.chain = 3
        sim.state.score.chainSecondsLeft = tuning.scoringRules.chain.windowSeconds
        sim.state.vehicles = []
        for _ in 0..<(Int(tuning.scoringRules.chain.windowSeconds * 60) + 2) {
            sim.state.tick += 1
            events += sim.stepScoring(events: [])
        }
        #expect(events.contains(.chainBroken(length: 3)))
        #expect(sim.state.score.chainMultiplier == 1)
    }

    @Test func a_reset_breaks_the_chain() throws {
        var sim = try chained(4)
        sim.state.score.chain = 3
        sim.state.tick += 1
        let events = sim.stepScoring(events: [.playerReset(.playerRequested)])
        #expect(events.contains(.chainBroken(length: 3)))
        #expect(sim.state.score.chain == 0)
    }
}
