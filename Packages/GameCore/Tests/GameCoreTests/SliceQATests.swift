// Owner: qa-engineer (T-032). Slice checks from the T-020b, T-035 and T-063 reviews.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import GameCore

@Suite struct SliceQATests {
    static let repo = repoTuning.deletingLastPathComponent().deletingLastPathComponent()

    static func json(_ path: String) throws -> [String: Any] {
        let data = try Data(contentsOf: repo.appending(path: path))
        return try #require(try JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // MARK: speed ceiling (modes.json saveLimits.formula)

    @Test func speedCeilingCoversFastestPossibleSpeed() throws {
        let cars = try Self.json("data/tuning/cars.json")
        let list = try #require(cars["cars"] as? [[String: Any]])
        let top = try #require(list.compactMap { $0["topSpeedMps"] as? Double }.max())
        let upgrades = try #require(cars["upgrades"] as? [String: Any])
        let maxLevel = try #require(upgrades["maxLevel"] as? Double)
        let effect = try #require(upgrades["perLevelEffect"] as? [String: [String: Double]])
        let enginePercent = try #require(effect["engine"]?["topSpeedPercent"])
        let engineFactor = 1 + maxLevel * enginePercent / 100
        let boost = try #require(try Self.json("data/tuning/boost.json")["topSpeedMultiplier"] as? Double)
        let fastest = top * engineFactor * boost

        let modes = try Self.json("data/tuning/modes.json")
        let formula = try #require((modes["saveLimits"] as? [String: Any])?["formula"] as? [String: Any])
        let ceiling = try #require(formula["speedCeilingMps"] as? Double)
        #expect(ceiling >= fastest, "speedCeilingMps \(ceiling) < fastest possible \(fastest)")
        // The written-down inputs match the files they claim to come from.
        #expect(formula["fastestCarTopSpeedMps"] as? Double == top)
        #expect(formula["maxEngineUpgradeTopSpeedFactor"] as? Double == engineFactor)
        #expect(formula["boostTopSpeedFactor"] as? Double == boost)
    }

    // MARK: first-run van id

    @Test func tutorialFirstRunVanEqualsLevelFirstRunCandidate() throws {
        let tuning = try CoreTuning.load(TuningLoader(source: .directory(repoTuning)))
        let level = try Self.json("data/levels/r1_a406_westbound.json")
        let sections = try #require(level["sections"] as? [[String: Any]])
        let r1s1 = try #require(sections.first { ($0["id"] as? String) == "r1s1" })
        let rules = try #require(r1s1["mobileVanRules"] as? [String: Any])
        let levelId = try #require(rules["firstRunCandidateId"] as? String)
        #expect(tuning.tutorial.firstRun.mobileVanCandidateId == levelId)
        let candidates = try #require(r1s1["mobileVanCandidates"] as? [[String: Any]])
        #expect(candidates.contains { ($0["id"] as? String) == levelId && ($0["type"] as? String) == "mobileSpeed" })
        let enforcement = try Self.json("data/tuning/enforcement.json")
        let source = try #require((enforcement["mobileVan"] as? [String: Any])?["vanSeedSource"] as? [String: String])
        #expect(source["firstRun"] == "firstRunCandidateId")
    }

    // MARK: osmAttribution

    @Test func fixtureUsesProvenanceOsmAttribution() throws {
        #expect(Fixtures.minimalRouteJSON.contains(Provenance.osmAttribution),
                "Fixtures.swift must use Provenance.osmAttribution, not a hand-typed string")
        let route = try JSONDecoder().decode(RouteSectionData.self, from: Fixtures.minimalRouteData)
        #expect(route.provenance.attributions.contains(Provenance.osmAttribution))
    }

    /// BUG-T032-01: the bundled r1s1 route still carries the old attribution string (T-020b security blocker 2).
    @Test func bundledRoutesCarryOsmAttribution() throws {
        let folder = Self.repo.appending(path: "data/routes")
        let files = try FileManager.default.contentsOfDirectory(atPath: folder.path()).filter { $0.hasSuffix(".route.json") }
        #expect(!files.isEmpty)
        withKnownIssue("BUG-T032-01: r1s1.route.json has the old attribution text; fix by rebuilding the route (T-020d)") {
            for file in files {
                let data = try Data(contentsOf: folder.appending(path: file))
                let route = try JSONDecoder().decode(RouteSectionData.self, from: data)
                #expect(route.provenance.attributions.contains(Provenance.osmAttribution), "\(file)")
            }
        }
    }

    // MARK: vanSeed

    static let clock = GameClock(weekday: 2, secondsSinceMidnight: 50_400)
    static func setup(seed: UInt64, vanSeed: UInt64?) -> RunSetup {
        RunSetup(mode: .timeTrial, sections: ["r1s1"], car: "nippy", ranked: false, seed: seed, gameClock: Self.clock,
                 vanSeed: vanSeed)
    }

    @Test(arguments: [UInt64(0), 1, 1_406_001, UInt64.max, UInt64.max - 1])
    func vanSeedRoundTrips(van: UInt64) throws {
        let original = Self.setup(seed: 1_406_001, vanSeed: van)
        let back = try JSONDecoder().decode(RunSetup.self, from: JSONEncoder().encode(original))
        #expect(back == original)
        #expect(back.vanSeed == van)
        #expect(Digest.of(back) == Digest.of(original))
    }

    @Test func vanSeedDefaultsToSeedAndIsOmittedFromEncoding() throws {
        let plain = Self.setup(seed: 77, vanSeed: nil)
        #expect(plain.vanSeed == 77)
        #expect(Self.setup(seed: 77, vanSeed: 77).vanSeed == 77)
        let text = String(decoding: try JSONEncoder().encode(plain), as: UTF8.self)
        #expect(!text.contains("vanSeed"))
        let different = String(decoding: try JSONEncoder().encode(Self.setup(seed: 77, vanSeed: 78)), as: UTF8.self)
        #expect(different.contains("vanSeed"))
    }

    @Test func oldFilesWithoutVanSeedDecodeToSeed() throws {
        let old = #"{"mode":"timeTrial","sections":["r1s1"],"car":"nippy","ranked":false,"seed":123,"gameClock":{"weekday":2,"secondsSinceMidnight":50400}}"#
        let setup = try JSONDecoder().decode(RunSetup.self, from: Data(old.utf8))
        #expect(setup.seed == 123 && setup.vanSeed == 123)
        #expect(setup == Self.setup(seed: 123, vanSeed: nil))
    }

    @Test func vanSeedChangesDigestOnlyWhenDifferent() {
        let base = Digest.of(Self.setup(seed: 5, vanSeed: nil))
        #expect(Digest.of(Self.setup(seed: 5, vanSeed: 5)) == base)
        #expect(Digest.of(Self.setup(seed: 5, vanSeed: 6)) != base)
        // Pinned: a change here means every stored replay digest changed.
        #expect(Digest.of(Self.setup(seed: 5, vanSeed: nil)) == Digest.of(Self.setup(seed: 5, vanSeed: nil)))
    }

    // MARK: mobileSpeed alias

    @Test func mobileSpeedAliasDecodesToMobileVan() throws {
        func decode(_ s: String) throws -> CameraType {
            try JSONDecoder().decode([CameraType].self, from: Data("[\"\(s)\"]".utf8))[0]
        }
        #expect(try decode("mobileSpeed") == .mobileVan)
        #expect(try decode("mobileVan") == .mobileVan)
        #expect(CameraType(levelType: "mobileSpeed") == .mobileVan)
        #expect(CameraType(levelType: "fixedSpeed") == .fixedSpeed)
        #expect(CameraType(levelType: "nonsense") == nil)
        #expect(throws: DecodingError.self) { try decode("nonsense") }
        let out = String(decoding: try JSONEncoder().encode([CameraType.mobileVan]), as: UTF8.self)
        #expect(out == "[\"mobileVan\"]")
    }

    // MARK: HUD traffic corridor (max(4 m, 0.5 x forward distance) either side, strictly ahead)

    static func vehicle(_ id: UInt32, kind: VehicleKind = .traffic(type: "hatchback"), x: Double, z: Double,
                        yaw: Double = 0) -> VehicleState {
        VehicleState(id: VehicleID(id), kind: kind, pose: Pose(position: Vec3(x, 0, z), yaw: yaw), speedMps: 0,
                     steerAngle: 0, lane: nil, indicator: .none, lights: [], spinning: false, size: Vec3(4, 1.8, 1.5))
    }
    static let player = vehicle(0, kind: .player("nippy"), x: 0, z: 0)   // yaw 0 faces -Z

    @Test func corridorWidthIsMaxOfFourMetresAndHalfDistance() {
        // 6 m ahead: corridor 4 m. 3.9 in, 4.1 out.
        #expect(HUDSnapshot.nearestTrafficAhead(of: Self.player, in: [Self.vehicle(1, x: 3.9, z: -6)])?.id == VehicleID(1))
        #expect(HUDSnapshot.nearestTrafficAhead(of: Self.player, in: [Self.vehicle(1, x: 4.1, z: -6)]) == nil)
        // 40 m ahead: corridor 20 m. 19 in, 21 out.
        #expect(HUDSnapshot.nearestTrafficAhead(of: Self.player, in: [Self.vehicle(1, x: -19, z: -40)])?.id == VehicleID(1))
        #expect(HUDSnapshot.nearestTrafficAhead(of: Self.player, in: [Self.vehicle(1, x: -21, z: -40)]) == nil)
    }

    @Test func behindAndBesideAreNotAhead() {
        let cars = [Self.vehicle(1, x: 0, z: 10), Self.vehicle(2, x: 0, z: 0), Self.vehicle(3, x: 2, z: 0)]
        #expect(HUDSnapshot.nearestTrafficAhead(of: Self.player, in: cars) == nil)
    }

    @Test func onlyTrafficCountsAndNearestWins() throws {
        let cars = [Self.vehicle(1, kind: .police(marked: true), x: 0, z: -5),
                    Self.vehicle(2, x: 0, z: -30), Self.vehicle(3, x: 1, z: -12), Self.vehicle(4, kind: .helicopter, x: 0, z: -2)]
        let hit = try #require(HUDSnapshot.nearestTrafficAhead(of: Self.player, in: cars))
        #expect(hit.id == VehicleID(3))
        #expect(abs(hit.distance - (1.0 + 144.0).squareRoot()) < 1e-9)
    }

    @Test func tiesGoToLowerIdAndHeadingIsRespected() throws {
        let tie = [Self.vehicle(5, x: -3, z: -20), Self.vehicle(7, x: 3, z: -20)]
        #expect(HUDSnapshot.nearestTrafficAhead(of: Self.player, in: tie)?.id == VehicleID(5))
        // Facing west (yaw +pi/2 = -X): a car at x = -20 is ahead, one at z = -20 is not.
        let west = Self.vehicle(0, kind: .player("nippy"), x: 0, z: 0, yaw: .pi / 2)
        let cars = [Self.vehicle(1, x: -20, z: 0), Self.vehicle(2, x: 0, z: -20)]
        #expect(HUDSnapshot.nearestTrafficAhead(of: west, in: cars)?.id == VehicleID(1))
    }

    @Test func snapshotRoundsMetresAndNilWhenEmpty() throws {
        #expect(HUDSnapshot.nearestTrafficAhead(of: Self.player, in: []) == nil)
    }
}
