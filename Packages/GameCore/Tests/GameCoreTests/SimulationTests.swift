// Owner: qa-engineer (starter tests written by technical-architect in T-003).
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import GameCore

/// `<repo>/data/tuning`, found from this file's path (works in `swift test` and the simulator).
let repoTuning = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
    .deletingLastPathComponent().deletingLastPathComponent()
    .appending(path: "data/tuning")

@Suite struct SimulationTests {
    let setup = RunSetup(mode: .timeTrial, sections: ["r1s1"], car: "nippy", ranked: false, seed: 1_406_001,
                         gameClock: GameClock(weekday: 2, secondsSinceMidnight: 50_400))

    @Test func realTuningLoads() throws {
        let tuning = try CoreTuning.load(TuningLoader(source: .directory(repoTuning)))
        #expect(tuning.tickRate.hz == 60)
        #expect(tuning.world.mapScale == 1)
    }

    @Test func goAfterCountdownAndDeterministic() throws {
        let tuning = try CoreTuning.load(TuningLoader(source: .directory(repoTuning)))
        func run() -> (RunState, [GameEvent]) {
            var sim = Simulation(setup: setup, tuning: tuning, road: StraightRoad())
            var all: [GameEvent] = []
            for _ in 0..<(tuning.tickRate.hz * 5) { all += sim.step(input: .neutral, dt: sim.tickRate.dt) }
            return (sim.state, all)
        }
        let (a, eventsA) = run()
        let (b, _) = run()
        #expect(eventsA.contains(.go))
        #expect(a.phase == .running)
        #expect(Digest.of(a) == Digest.of(b))
    }
}
