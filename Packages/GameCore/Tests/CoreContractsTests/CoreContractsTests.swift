// Owner: qa-engineer (starter tests written by technical-architect in T-003).
import Foundation
import Testing
@testable import CoreContracts
import CoreTestSupport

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

    @Test func nonFiniteAndNegativeFramesAddNothing() {
        var acc = FixedStepAccumulator(rate: .standard)
        _ = acc.advance(frameSeconds: 1.0 / 120)
        let before = acc.accumulated
        for bad in [Double.nan, .infinity, -.infinity, -1] {
            #expect(acc.advance(frameSeconds: bad) == 0)
            #expect(acc.accumulated == before)
        }
        #expect(acc.advance(frameSeconds: 1.0 / 120) == 1) // still works afterwards
    }

    @Test func tickRateDecodingRejectsNonPositive() throws {
        #expect(try JSONDecoder().decode(TickRate.self, from: Data(#"{"hz":60}"#.utf8)) == .standard)
        for bad in ["0", "-30"] {
            #expect(throws: DecodingError.self) {
                try JSONDecoder().decode(TickRate.self, from: Data(#"{"hz":\#(bad)}"#.utf8))
            }
        }
    }
}

@Suite struct InputTests {
    @Test func quantisesAndClamps() {
        let input = PlayerInput(steer: 2, throttle: -1, brake: 0.5)
        #expect(input.steerQ == 127)
        #expect(input.throttleQ == 0)
        #expect(input.brakeQ == 127)
    }

    @Test func decodingClampsLikeInit() throws {
        let input = try JSONDecoder().decode(
            PlayerInput.self, from: Data(#"{"steerQ":-128,"throttleQ":255,"brakeQ":0,"buttons":1}"#.utf8))
        #expect(input.steerQ == -127)
        #expect(input.throttleQ == 255)
        #expect(input.buttons == .boost)
    }

    @Test func decodingRejectsUnknownButtons() {
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode(PlayerInput.self,
                                     from: Data(#"{"steerQ":0,"throttleQ":0,"brakeQ":0,"buttons":128}"#.utf8))
        }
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

@Suite struct IdentifierCodingTests {
    @Test func idsAreSingleValueStrings() throws {
        let encoder = JSONEncoder()
        #expect(String(decoding: try encoder.encode(SectionID("r1s1")), as: UTF8.self) == #""r1s1""#)
        #expect(String(decoding: try encoder.encode(VehicleID(7)), as: UTF8.self) == "7")
        #expect(try JSONDecoder().decode([CarID].self, from: Data(#"["nippy","saunter"]"#.utf8)) == ["nippy", "saunter"])
        #expect(try JSONDecoder().decode(LaneRef.self, from: Data(#"{"road":"r0","lane":2}"#.utf8))
                == LaneRef(road: "r0", lane: 2))
    }
}

@Suite struct RouteDataCodingTests {
    @Test func handWrittenRouteFileDecodes() throws {
        let route = try JSONDecoder().decode(RouteSectionData.self, from: Fixtures.minimalRouteData)
        // The fixture is a format 1 file (T-093: current is 2, and 1 is still read during M2).
        #expect(route.formatVersion == 1)
        #expect(RouteSectionData.supportedFormatVersions.contains(route.formatVersion))
        #expect(route.section == "t1s1")
        #expect(route.route == "t1")
        #expect(route.roads.first?.id == "t1s1_r0")
        #expect(route.roads.first?.lanes.map(\.kind) == [.general, .bus])
        #expect(route.roads.first?.lanes.first?.busHours == nil)
        #expect(route.roads.first?.drivableLengthMetres == nil)
        #expect(route.routePath.roads == ["t1s1_r0"])
        #expect(route.routePath.start.position == Vec3(1.8, 0, -5))
        #expect(route.cameras.first?.id == "t1s1_cam1")
        #expect(route.cameras.first?.enforcesRoad == "t1s1_r0")
        #expect(route.cameras.first?.exitLine == nil)
        #expect(route.shopSlots.first?.spinOff == "so_c01")
        #expect(route.bounds.max == Vec2(60, 10))
    }

    @Test func loaderRejectsOtherFormatVersions() throws {
        // T-093: 1 and 2 are supported, so the first unknown version is 3.
        let json = Fixtures.minimalRouteJSON.replacingOccurrences(of: #""formatVersion": 1"#, with: #""formatVersion": 3"#)
        let loader = TuningLoader(source: .inMemory(["t1s1.route.json": Data(json.utf8)]))
        #expect(throws: DataError.unsupportedFormatVersion(file: "t1s1.route.json", found: 3, supported: 2)) {
            try loader.loadRoute("t1s1")
        }
    }

    @Test func loaderReadsTheFixture() throws {
        let loader = TuningLoader(source: .inMemory(["t1s1.route.json": Fixtures.minimalRouteData]))
        #expect(try loader.loadRoute("t1s1").routePath.lengthMetres == 1185)
    }
}

@Suite struct SaveGameCodingTests {
    let save = SaveGame(coins: 1200, xp: 340, ownedCars: ["nippy", "saunter"], selectedCar: "saunter",
                        bests: [SectionBest(section: "r1s1", mode: .timeTrial, ranked: true, bestFinalSeconds: 181.5,
                                            bestPoints: nil, bestMedal: .silver, ghostFile: "r1s1-timeTrial-true.ghost")],
                        settings: .defaults, tutorialCompleted: true)

    @Test func roundTrips() throws {
        let data = try JSONEncoder().encode(save)
        #expect(try JSONDecoder().decode(SaveGame.self, from: data) == save)
    }

    @Test func idsAreStoredAsPlainStrings() throws {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let json = String(decoding: try encoder.encode(save), as: UTF8.self)
        #expect(json.contains(#""ownedCars":["nippy","saunter"]"#))
        #expect(json.contains(#""selectedCar":"saunter""#))
        #expect(json.contains(#""section":"r1s1""#))
        #expect(!json.contains("rawValue"))
    }
}

@Suite struct OldFilesStillDecodeTests {
    @Test func versionOneSaveDecodesUnchanged() throws {
        // A literal v1 payload (Time Trial best, no bestPoints key), as written before T-044.
        let json = """
        {"bests":[{"bestFinalSeconds":181.5,"bestMedal":"silver","mode":"timeTrial","ranked":false,"section":"r1s1"}],\
        "coins":1200,"ownedCars":["nippy"],"selectedCar":"nippy","settings":{"colourBlindMode":"off","controlScale":1,\
        "effectsVolume":1,"hapticsEnabled":true,"musicVolume":0.8,"reduceMotion":false},"tutorialCompleted":true,\
        "version":1,"xp":340}
        """
        let save = try JSONDecoder().decode(SaveGame.self, from: Data(json.utf8))
        #expect(save.coins == 1200 && save.xp == 340 && save.tutorialCompleted)
        #expect(save.bests.first?.bestFinalSeconds == 181.5)
        #expect(save.bests.first?.bestPoints == nil)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        #expect(String(decoding: try encoder.encode(save), as: UTF8.self) == json)
    }

    @Test func cameraPassedIsADistinctEventAndOldEventsKeepTheirEncoding() throws {
        let passed = GameEvent.cameraPassed("v1"), legal = GameEvent.cameraPassedLegally("v1")
        #expect(passed != legal)
        // The payload is the camera id only: no points.
        #expect(String(decoding: try JSONEncoder().encode(passed), as: UTF8.self) == #"{"cameraPassed":{"_0":"v1"}}"#)
        let old = Data(#"{"cameraPassedLegally":{"_0":"v1"}}"#.utf8)
        #expect(try JSONDecoder().decode(GameEvent.self, from: old) == legal)
    }
}

@Suite struct DigestTests {
    let setup = RunSetup(mode: .timeTrial, sections: ["r1s1"], car: "nippy", ranked: false, seed: 1_406_001,
                         gameClock: GameClock(weekday: 2, secondsSinceMidnight: 50_400))

    @Test func pinnedDigest() {
        // Pins sorted-key JSON + FNV-1a. If this changes, every stored replay fingerprint breaks.
        // Independently computed (Python json.dumps sort_keys + FNV-1a 64) over:
        // {"car":"nippy","gameClock":{"secondsSinceMidnight":50400,"weekday":2},"mode":"timeTrial",
        //  "ranked":false,"sections":["r1s1"],"seed":1406001}
        #expect(Digest.of(setup) == 0x3E79_83CE_A513_6E43)
    }

    @Test func differentValuesDiffer() {
        var other = setup
        other.seed += 1
        #expect(Digest.of(setup) != Digest.of(other))
    }

    @Test func nonFiniteFloatsGetRealDistinctDigests() {
        let nan = Digest.of([Double.nan])
        let inf = Digest.of([Double.infinity])
        #expect(nan != 0 && inf != 0)
        #expect(nan != inf)
        #expect(nan != Digest.of([0.0]))
    }
}
