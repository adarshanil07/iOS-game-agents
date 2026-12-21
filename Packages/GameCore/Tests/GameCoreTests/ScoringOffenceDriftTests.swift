// Owner: gameplay-engineer (T-103). A drift open when an offence ends the run is banked before `ended`, so the result
// and the score state agree.
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import TrafficAI
@testable import GameCore

@Suite struct ScoringOffenceDriftTests {
    @Test func an_offence_that_ends_the_run_banks_the_open_drift_before_the_result_is_built() throws {
        let graph = try loadR1S1Graph()
        var found: (Simulation, [GameEvent])?
        for seed in UInt64(1)...60 {
            let setup = driveSetup(mode: .cleanLicence, section: "r1s1", seed: seed)
            var sim = try Simulation(setup: setup, tuning: emptyRoadTuning(), road: graph)
            guard let van = sim.enforcement.activeVans.first, ["r1s1_van1", "r1s1_van2"].contains(van.rawValue) else { continue }
            var bot = RouteFollower(graph: graph, cruise: 70 * 0.44704)
            var events = sim.tick(.neutral, count: 60 * 4)
            for _ in 0..<(60 * 300) where sim.state.route.distanceAlongMetres < 2_400 {
                sim.scorer.drift = DriftTrack(rawPoints: 50, seconds: 2)               // a drift is always open going in
                events += sim.tick(bot.input(for: sim.state.player))
                if case .ended = sim.state.phase { break }
            }
            found = (sim, events)
            break
        }
        let (sim, events) = try #require(found)
        #expect(sim.state.phase == .ended(.offence))
        let result = try #require(events.compactMap { event -> RunResult? in if case .ended(let r) = event { r } else { nil } }.first)
        #expect(result.points == sim.state.score.points)
        #expect(sim.scorer.drift == nil)
        let driftIndex = try #require(events.lastIndex { if case .driftEnded = $0 { true } else { false } })
        let endedIndex = try #require(events.firstIndex { if case .ended = $0 { true } else { false } })
        #expect(driftIndex < endedIndex)
    }
}
