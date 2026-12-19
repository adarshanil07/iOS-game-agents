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
    let setup = RunSetup(mode: .timeTrial, sections: ["t1s1"], car: "nippy", ranked: false, seed: 1_406_001,
                         gameClock: GameClock(weekday: 2, secondsSinceMidnight: 50_400))

    @Test func realTuningLoads() throws {
        let tuning = try CoreTuning.load(TuningLoader(source: .directory(repoTuning)))
        #expect(tuning.tickRate.hz == 60)
        #expect(tuning.world.mapScale == 1)
    }

    @Test func goAfterCountdownAndDeterministic() throws {
        let tuning = try CoreTuning.load(TuningLoader(source: .directory(repoTuning)))
        func run() throws -> (RunState, [GameEvent]) {
            var sim = try Simulation(setup: setup, tuning: tuning, road: StraightRoad())
            var all: [GameEvent] = []
            for _ in 0..<(tuning.tickRate.hz * 5) { all += sim.step(input: .neutral, dt: sim.tickRate.dt) }
            return (sim.state, all)
        }
        let (a, eventsA) = try run()
        let (b, _) = try run()
        #expect(eventsA.contains(.go))
        #expect(a.phase == .running)
        #expect(Digest.of(a) == Digest.of(b))
    }

    @Test func goLandsOnTheExactTick() throws {
        let tuning = try CoreTuning.load(TuningLoader(source: .directory(repoTuning)))
        let goTick = Int((tuning.modes.countdown.seconds * Double(tuning.tickRate.hz)).rounded())
        var sim = try Simulation(setup: setup, tuning: tuning, road: StraightRoad())
        var countdownEvents: [Int] = []
        for tick in 1...goTick {
            let events = sim.step(input: .neutral, dt: sim.tickRate.dt)
            for case .countdown(let left) in events { countdownEvents.append(left) }
            if tick < goTick {
                #expect(!events.contains(.go), "GO early at tick \(tick)")
                #expect(sim.state.phase != .running)
            } else {
                #expect(events.contains(.go))
                #expect(sim.state.phase == .running)
            }
        }
        // 3 s countdown: the HUD hears 2 and 1 (3 is shown from the start), then GO.
        let shown = Int(tuning.modes.countdown.seconds.rounded(.up))
        #expect(countdownEvents == Array((1..<shown).reversed()))
        #expect(sim.state.drivenSeconds == 0)
        _ = sim.step(input: .neutral, dt: sim.tickRate.dt)
        #expect(sim.state.drivenSeconds == sim.tickRate.dt)
    }

    @Test func playerComesFromTuningAndRoad() throws {
        let tuning = try CoreTuning.load(TuningLoader(source: .directory(repoTuning)))
        let road = StraightRoad(laneCount: 2)
        let sim = try Simulation(setup: setup, tuning: tuning, road: road)
        let car = try tuning.cars.car("nippy")
        #expect(sim.state.player.size == Vec3(car.lengthM, car.widthM, car.heightM))
        #expect(sim.state.player.pose == road.startPose)
        #expect(sim.state.route.totalMetres == road.routeLengthMetres)
    }

    @Test func unknownCarIsAnError() throws {
        let tuning = try CoreTuning.load(TuningLoader(source: .directory(repoTuning)))
        var bad = setup
        bad.car = "no_such_car"
        #expect(throws: DataError.self) { try Simulation(setup: bad, tuning: tuning, road: StraightRoad()) }
    }
}
