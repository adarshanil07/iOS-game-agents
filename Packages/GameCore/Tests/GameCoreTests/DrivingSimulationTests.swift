// Owner: gameplay-engineer (T-023). The Simulation wires traffic and cameras and acts on their results.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
import Enforcement
@testable import TrafficAI
@testable import GameCore

@Suite struct DrivingSimulationTests {
    let graph: RoadGraph
    init() throws { graph = try loadR1S1Graph() }

    func setup(mode: GameMode = .timeTrial, seed: UInt64 = 1_406_001, vanSeed: UInt64? = nil) -> RunSetup {
        driveSetup(mode: mode, section: "r1s1", seed: seed, vanSeed: vanSeed)
    }

    /// A van seed whose pick contains `van` (the pick depends only on the seed).
    func vanSeed(picking van: CameraID, mode: GameMode = .timeTrial) throws -> UInt64 {
        for candidate in UInt64(1)...400 {
            let sim = try Simulation(setup: setup(mode: mode, vanSeed: candidate), tuning: emptyRoadTuning(), road: graph)
            if sim.enforcement.activeVans.contains(van) { return candidate }
        }
        Issue.record("no van seed picks \(van)")
        return 1
    }

    /// Drives the route at `mph` until route distance `stopAt`, returning all events.
    func drive(_ sim: inout Simulation, mph: Double, until stopAt: Double) -> [GameEvent] {
        var bot = RouteFollower(graph: graph, cruise: mph * 0.44704)
        var events = sim.tick(.neutral, count: 60 * 4)
        for _ in 0..<(60 * 300) where sim.state.route.distanceAlongMetres < stopAt {
            events += sim.tick(bot.input(for: sim.state.player))
            if case .ended = sim.state.phase { break }
        }
        return events
    }

    /// Real tuning with busier roads, so a short run meets several cars.
    func busyTuning() throws -> CoreTuning {
        try loadTuning { tuning in
            for key in tuning.traffic.densityVehiclesPerLaneKm.keys { tuning.traffic.densityVehiclesPerLaneKm[key]? *= 12 }
        }
    }

    @Test func the_simulation_builds_the_real_traffic_director_and_it_spawns_cars() throws {
        var sim = try Simulation(setup: setup(), tuning: loadTuning(), road: graph)
        var spawned = 0
        for _ in 0..<(60 * 20) { spawned += sim.tick(fullThrottle).filter { if case .vehicleSpawned = $0 { true } else { false } }.count }
        #expect(spawned > 0)
        #expect(!sim.state.vehicles.isEmpty)
        #expect(sim.state.vehicles == sim.state.vehicles.sorted { $0.id < $1.id })
    }

    @Test func traffic_is_identical_when_only_the_van_seed_differs() throws {
        let a = try vanSeed(picking: "r1s1_van1")
        var b = a
        for candidate in (a + 1)...(a + 400) {
            let sim = try Simulation(setup: setup(vanSeed: candidate), tuning: emptyRoadTuning(), road: graph)
            if !sim.enforcement.activeVans.contains("r1s1_van1") { b = candidate; break }
        }
        #expect(a != b)
        var first = try Simulation(setup: setup(vanSeed: a), tuning: busyTuning(), road: graph)
        var second = try Simulation(setup: setup(vanSeed: b), tuning: busyTuning(), road: graph)
        #expect(first.enforcement.activeVans != second.enforcement.activeVans)
        var seenCars = 0
        var bot = RouteFollower(graph: graph, cruise: 45 * 0.44704)
        for _ in 0..<(60 * 4) { first.tick(); second.tick() }
        for t in 0..<(60 * 120) {
            let input = bot.input(for: first.state.player)       // both runs get exactly the same inputs
            first.tick(input)
            second.tick(input)
            if t % 10 == 0 { #expect(first.state.vehicles == second.state.vehicles, "traffic differs at tick \(t)") }
            seenCars = max(seenCars, first.state.vehicles.count)
        }
        #expect(seenCars > 0)
        #expect(first.state.player == second.state.player)
    }

    @Test func a_speeding_pass_of_the_van_gives_one_ticket_with_the_time_penalty_and_coin_fine() throws {
        let seed = try vanSeed(picking: "r1s1_van1")
        var sim = try Simulation(setup: setup(vanSeed: seed), tuning: emptyRoadTuning(), road: graph)
        let events = drive(&sim, mph: 70, until: 1_100)
        let effect = try #require(sim.tuning.enforcement.ticketEffectByMode["timeTrial"])
        #expect(events.tickets.count == 1)
        #expect(events.flashes == [CameraID("r1s1_van1")])
        #expect(sim.state.penalties.filter { if case .ticket = $0.reason { true } else { false } }.count == 1)
        let ticket = try #require(sim.state.penalties.first)
        #expect(ticket.timeSeconds == effect.timePenaltySeconds)
        #expect(ticket.coinFine == effect.coinFine)
        #expect(effect.coinFine > 0)
        #expect(sim.state.player.speedMps > 0 && sim.stats.tickets == 1)
    }

    @Test func the_first_run_waives_the_coin_fine_but_keeps_the_time_penalty() throws {
        var sim = try Simulation(setup: setup(), tuning: emptyRoadTuning(), road: graph, firstRun: true)
        #expect(sim.enforcement.activeVans == ["r1s1_van1"])                // the fixed tutorial spot
        let events = drive(&sim, mph: 70, until: 1_100)
        let ticket = try #require(events.tickets.first)
        #expect(ticket.coinFine == 0)
        #expect(ticket.timeSeconds == sim.tuning.enforcement.ticketEffectByMode["timeTrial"]?.timePenaltySeconds)
        #expect(sim.state.penalties.first?.coinFine == 0)
        #expect(events.tickets.count == 1)
    }

    @Test func the_first_run_scales_traffic_density_by_the_tutorial_factor() throws {
        let tuning = try loadTuning()
        let factor = tuning.tutorial.firstRun.trafficDensityFactor
        let normal = try Simulation(setup: setup(), tuning: tuning, road: graph)
        let tutorial = try Simulation(setup: setup(), tuning: tuning, road: graph, firstRun: true)
        let base = try #require(normal.traffic.config?.tuning.densityVehiclesPerLaneKm)
        let thin = try #require(tutorial.traffic.config?.tuning.densityVehiclesPerLaneKm)
        #expect(factor < 1)
        for (road, density) in base { #expect(abs((thin[road] ?? -1) - density * factor) < 1e-12) }
    }

    @Test func a_ticket_that_breaks_the_chain_ends_the_chain() throws {
        let seed = try vanSeed(picking: "r1s1_van1")
        var sim = try Simulation(setup: setup(vanSeed: seed), tuning: emptyRoadTuning(), road: graph)
        sim.state.score.chain = 5
        sim.state.score.chainMultiplier = 2
        let events = drive(&sim, mph: 70, until: 1_100)
        #expect(events.contains(.chainBroken(length: 5)))
        #expect(sim.state.score.chain == 0)
    }

    @Test func a_clean_licence_ticket_ends_the_run_with_an_offence() throws {
        var found: (Simulation, [GameEvent])?
        // Clean Licence picks two vans by seed; use the first seed whose first van is early on the route.
        for seed in UInt64(1)...60 {
            var sim = try Simulation(setup: setup(mode: .cleanLicence, seed: seed), tuning: emptyRoadTuning(), road: graph)
            guard let van = sim.enforcement.activeVans.first, ["r1s1_van1", "r1s1_van2"].contains(van.rawValue) else { continue }
            let events = drive(&sim, mph: 70, until: 2_400)
            found = (sim, events)
            break
        }
        let (sim, events) = try #require(found)
        #expect(sim.state.phase == .ended(.offence))
        let result = try #require(events.compactMap { event -> RunResult? in if case .ended(let r) = event { r } else { nil } }.first)
        #expect(result.outcome == .offence)
        #expect(result.stats.tickets == 1)
        // Nothing moves after the run has ended.
        var after = sim
        let before = after.state
        after.tick(fullThrottle, count: 30)
        #expect(after.state.player == before.player)
    }
}
