// Owner: qa-engineer (starter tests written by technical-architect in T-003).
import Foundation
import Testing
@testable import CoreContracts

@Suite struct SeededGeneratorTests {
    @Test func sameSeedSameSequence() {
        var a = SeededGenerator(seed: 1_406_001)
        var b = SeededGenerator(seed: 1_406_001)
        for _ in 0..<1000 { #expect(a.next() == b.next()) }
    }

    @Test func knownFirstValueIsStable() {
        // Pins the algorithm: if this changes, every stored seed, ghost and replay breaks.
        var g = SeededGenerator(seed: 0)
        #expect(g.next() == 0x99EC_5F36_CB75_F2B4)
    }

    @Test func streamsAreIndependent() {
        var traffic = SeededGenerator.stream(.traffic, seed: 42)
        var police = SeededGenerator.stream(.police, seed: 42)
        #expect(traffic.next() != police.next())
    }

    @Test func unitDoubleInRange() {
        var g = SeededGenerator(seed: 7)
        for _ in 0..<10_000 {
            let d = g.nextUnitDouble()
            #expect(d >= 0 && d < 1)
        }
    }

    @Test func fnvMatchesReferenceVector() {
        #expect(FNV1a64.hash("") == 0xcbf2_9ce4_8422_2325)
        #expect(FNV1a64.hash("a") == 0xaf63_dc4c_8601_ec8c)
    }
}

@Suite struct FixedStepTests {
    @Test func accumulatorRunsWholeTicks() {
        var acc = FixedStepAccumulator(rate: .standard)
        #expect(acc.advance(frameSeconds: 1.0 / 120) == 0)
        #expect(acc.advance(frameSeconds: 1.0 / 120) == 1)
        #expect(acc.advance(frameSeconds: 1.0) == 15) // clamped to 0.25 s
    }
}

@Suite struct InputTests {
    @Test func quantisesAndClamps() {
        let input = PlayerInput(steer: 2, throttle: -1, brake: 0.5)
        #expect(input.steerQ == 127)
        #expect(input.throttleQ == 0)
        #expect(input.brakeQ == 127)
    }

    @Test func inputLogRunLengthEncodes() {
        let setup = RunSetup(mode: .timeTrial, sections: ["r1s1"], car: "nippy", ranked: false, seed: 1,
                             gameClock: GameClock(weekday: 2, secondsSinceMidnight: 50_400))
        var log = InputLog(setup: setup, tickRate: .standard, dataFingerprint: 0)
        for _ in 0..<100 { log.append(.neutral) }
        log.append(PlayerInput(steer: 0, throttle: 1, brake: 0))
        #expect(log.runs.count == 2)
        #expect(log.tickCount == 101)
    }
}

@Suite struct FeatureFlagTests {
    @Test func rankedNeedsSwitchOn() {
        #expect(FeatureFlags.thirteenPlus.allowsRanked(requested: true))
        #expect(!FeatureFlags.ninePlus.allowsRanked(requested: true))
    }
}

@Suite struct TuningLoaderTests {
    struct Sample: TuningFile {
        static let fileName = "sample.json"
        var speed: Double
    }

    @Test func ignoresDesignerNotes() throws {
        let json = Data(#"{"_owner":"game-designer","speed":12.5}"#.utf8)
        let loader = TuningLoader(source: .inMemory(["sample.json": json]))
        #expect(try loader.load(Sample.self).speed == 12.5)
    }

    @Test func namesTheMissingKey() {
        let loader = TuningLoader(source: .inMemory(["sample.json": Data("{}".utf8)]))
        #expect(throws: DataError.invalid(file: "sample.json", reason: "missing key speed")) {
            try loader.load(Sample.self)
        }
    }
}
