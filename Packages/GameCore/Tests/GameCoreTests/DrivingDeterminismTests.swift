// Owner: gameplay-engineer (T-023). GDD 4.11 / contract: the same setup, data and inputs replay bit for bit.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

@Suite struct DrivingDeterminismTests {
    let graph: RoadGraph
    init() throws { graph = try loadR1S1Graph() }

    let setup = driveSetup(mode: .timeTrial, section: "r1s1", seed: 1_406_001, vanSeed: 99)
    let minutes = 3.0

    /// Records a 3-minute drive of the real route: a lane-following bot with a few brake taps, in an `InputLog`.
    func recordLog(tuning: CoreTuning) throws -> (InputLog, [UInt64]) {
        var sim = try Simulation(setup: setup, tuning: tuning, road: graph)
        var log = InputLog(setup: setup, tickRate: sim.tickRate, dataFingerprint: 1)
        var bot = RouteFollower(graph: graph, cruise: 22)
        var digests: [UInt64] = []
        let ticks = Int(minutes * 60 * Double(sim.tickRate.hz))
        for t in 0..<ticks {
            var input = t < 240 ? PlayerInput.neutral : bot.input(for: sim.state.player)
            if t % 1_300 > 1_240 { input = PlayerInput(steer: input.steer, throttle: 0, brake: 0.7) }    // brake taps
            log.append(input)
            sim.tick(input)
            if t % 60 == 0 { digests.append(Digest.of(sim.state)) }
        }
        digests.append(Digest.of(sim.state))
        return (log, digests)
    }

    func replay(_ log: InputLog, tuning: CoreTuning) throws -> [UInt64] {
        var sim = try Simulation(setup: log.setup, tuning: tuning, road: graph)
        var digests: [UInt64] = []
        for (t, input) in log.expanded().enumerated() {
            sim.tick(input)
            if t % 60 == 0 { digests.append(Digest.of(sim.state)) }
        }
        digests.append(Digest.of(sim.state))
        return digests
    }

    @Test func a_three_minute_recorded_log_replays_to_the_same_state_every_second() throws {
        let tuning = try loadTuning()
        let (log, recorded) = try recordLog(tuning: tuning)
        #expect(log.tickCount == Int(minutes * 60 * 60))
        #expect(log.runs.count > 10)
        let replayed = try replay(log, tuning: tuning)
        #expect(replayed == recorded)
        #expect(Set(recorded).count > 100)                       // the run really changes state, not a frozen car
    }

    @Test func the_log_survives_a_save_and_load_and_still_replays_exactly() throws {
        let tuning = try loadTuning()
        let (log, recorded) = try recordLog(tuning: tuning)
        let data = try JSONEncoder().encode(log)
        let loaded = try JSONDecoder().decode(InputLog.self, from: data)
        #expect(loaded == log)
        #expect(try replay(loaded, tuning: tuning).last == recorded.last)
    }
}
