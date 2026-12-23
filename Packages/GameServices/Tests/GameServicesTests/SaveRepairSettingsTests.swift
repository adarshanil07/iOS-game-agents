// Owner: platform-ui-engineer. T-104: tampered v2 settings are repaired, never fatal.
import CoreContracts
import Foundation
import Testing
@testable import GameServices

@Suite struct SaveRepairSettingsTests {
    static let limits = SaveLimits(maxCoins: 1_000_000, maxXP: 1_000_000, knownCars: ["nippy"], minimumSecondsBySection: [:],
                                   controlScale: 0.8...1.4, colourBlindModes: ["off"])

    func repaired(_ change: (inout SaveGame) -> Void) -> (SaveGame, [String]) {
        var save = SaveGame.fresh(starterCar: "nippy")
        change(&save)
        return SaveRepair.repair(save, starterCar: "nippy", limits: Self.limits)
    }

    @Test func cleanV2SettingsAreUntouched() {
        let (save, fixed) = repaired {
            $0.settings.steeringPreset = SteeringPreset(scheme: "tilt", sensitivity: 1.25)
            $0.settings.graphicsQuality = .high
            $0.settings.assists = DrivingAssists.Preset.pro.assists
        }
        #expect(fixed.isEmpty)
        #expect(save.settings.steeringPreset == SteeringPreset(scheme: "tilt", sensitivity: 1.25))
        #expect(save.settings.assists == DrivingAssists.off)
    }

    @Test func unknownSchemeResetsToDefaultAndKeepsSensitivity() {
        let (save, fixed) = repaired { $0.settings.steeringPreset = SteeringPreset(scheme: "teleport", sensitivity: 0.8) }
        #expect(save.settings.steeringPreset == SteeringPreset(scheme: "dragSteer", sensitivity: 0.8))
        #expect(fixed == ["settings.steeringPreset.scheme"])
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, 0, -1, -0.0, -1e300])
    func nonFiniteOrNonPositiveSensitivityResetsToDefault(bad: Double) {
        let (save, fixed) = repaired { $0.settings.steeringPreset = SteeringPreset(scheme: "dragSteer", sensitivity: bad) }
        #expect(save.settings.steeringPreset.sensitivity == 1.0)
        #expect(fixed == ["settings.steeringPreset.sensitivity"])
    }

    @Test func outOfListSensitivitySnapsToNearestOption() {
        #expect(repaired { $0.settings.steeringPreset.sensitivity = 1000 }.0.settings.steeringPreset.sensitivity == 1.25)
        #expect(repaired { $0.settings.steeringPreset.sensitivity = 0.0001 }.0.settings.steeringPreset.sensitivity == 0.8)
        #expect(repaired { $0.settings.steeringPreset.sensitivity = 1.1 }.0.settings.steeringPreset.sensitivity == 1.0)
    }

    /// Pins the tie rule: exactly between two options (1.125 is exact in binary) snaps to the lower one.
    @Test func midpointBetweenOptionsSnapsToTheLowerOne() {
        #expect(repaired { $0.settings.steeringPreset.sensitivity = 1.125 }.0.settings.steeringPreset.sensitivity == 1.0)
    }

    @Test func nonDefaultSensitivityRangeIsUsedWhenOptionsAreEmpty() {
        var limits = Self.limits
        limits.sensitivityOptions = []
        limits.sensitivityRange = SensitivityRange(min: 0.7, max: 1.5, default: 1.1)
        func run(_ s: Double) -> Double {
            var save = SaveGame.fresh(starterCar: "nippy")
            save.settings.steeringPreset.sensitivity = s
            return SaveRepair.repair(save, starterCar: "nippy", limits: limits).0.settings.steeringPreset.sensitivity
        }
        #expect(run(1000) == 1.5 && run(0.01) == 0.7)
    }

    @Test func sensitivityRangeFallbackMatchesShippedFile() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "data/tuning/controls.json")
        struct F: Decodable { struct M: Decodable { var sensitivityRange: SensitivityRange }; var steeringM2: M }
        let f = try JSONDecoder().decode(F.self, from: Data(contentsOf: url))
        #expect(f.steeringM2.sensitivityRange == .fallback && SensitivityRange.fallback.isValid)
    }

    @Test func emptySensitivityOptionsStillClampToHalfThroughTwo() {
        var limits = Self.limits
        limits.sensitivityOptions = []
        func run(_ s: Double) -> (Double, [String]) {
            var save = SaveGame.fresh(starterCar: "nippy")
            save.settings.steeringPreset.sensitivity = s
            let (out, fixed) = SaveRepair.repair(save, starterCar: "nippy", limits: limits)
            return (out.settings.steeringPreset.sensitivity, fixed)
        }
        #expect(run(1000).0 == 2.0 && run(1e308).0 == 2.0)
        #expect(run(0.01).0 == 0.5)
        #expect(run(1.3).0 == 1.3 && run(1.3).1.isEmpty)
        #expect(run(.nan).0 == 1.0)
    }

    @Test func limitsFromTuningDriveTheOptions() {
        var limits = Self.limits
        limits.steeringSchemes = ["buttonSteer"]; limits.sensitivityOptions = [2, 3]
        var save = SaveGame.fresh(starterCar: "nippy")
        save.settings.steeringPreset = SteeringPreset(scheme: "dragSteer", sensitivity: 1)
        let (out, fixed) = SaveRepair.repair(save, starterCar: "nippy", limits: limits)
        #expect(out.settings.steeringPreset == SteeringPreset(scheme: "buttonSteer", sensitivity: 2))
        #expect(fixed.count == 2)
    }

    @Test func defaultLimitsMatchControlsJson() throws {
        let url = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().appending(path: "data/tuning/controls.json")
        let json = try #require(JSONSerialization.jsonObject(with: Data(contentsOf: url)) as? [String: Any])
        let schemes = try #require(json["schemes"] as? [String])
        let m2 = try #require(json["steeringM2"] as? [String: Any])
        let options = try #require(m2["sensitivityOptions"] as? [Double])
        #expect(Set(schemes) == SaveLimits.defaultSteeringSchemes)
        #expect(options == SaveLimits.defaultSensitivityOptions)
    }

    /// Hand-edited JSON with unknown enum values decodes (D-A30) and the whole save survives repair.
    @Test func hostileJsonKeepsProgressAndNeverEnablesAnythingForbidden() throws {
        var json = try #require(JSONSerialization.jsonObject(
            with: JSONEncoder().encode(SaveGame.fresh(starterCar: "nippy"))) as? [String: Any])
        json["coins"] = 777
        var settings = try #require(json["settings"] as? [String: Any])
        settings["graphicsQuality"] = "ultra"
        settings["assists"] = ["steering": "max", "stability": "high", "traction": "high", "abs": "high", "counterSteer": "high"]
        settings["steeringPreset"] = ["scheme": "x", "sensitivity": 1e308]
        json["settings"] = settings
        let data = try JSONSerialization.data(withJSONObject: json)
        let decoded = try JSONDecoder().decode(SaveGame.self, from: data)
        let (save, _) = SaveRepair.repair(decoded, starterCar: "nippy", limits: Self.limits)
        #expect(save.coins == 777)
        #expect(save.settings.graphicsQuality == .automatic)
        #expect(save.settings.assists == PlayerSettings.defaultAssists)
        #expect(save.settings.steeringPreset == SteeringPreset(scheme: "dragSteer", sensitivity: 1.25))
    }

    @Test func tamperedPresetSurvivesFileRoundTrip() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "saverepair-\(UUID().uuidString)", directoryHint: .isDirectory)
        let store = FileSaveStore(directory: dir, keys: StaticKeys(), limits: Self.limits, migrator: .standard)
        var bad = SaveGame.fresh(starterCar: "nippy"); bad.coins = 50
        bad.settings.steeringPreset = SteeringPreset(scheme: "warp", sensitivity: -3)
        try await store.save(bad)
        let loaded = await store.load(starterCar: "nippy")
        #expect(loaded.save.coins == 50)
        #expect(loaded.save.settings.steeringPreset == .standard)
        #expect(Set(loaded.repairedFields) == ["settings.steeringPreset.scheme", "settings.steeringPreset.sensitivity"])
    }
}

private struct StaticKeys: SaveKeyStoring {
    func lookup() -> KeyLookup { .found(Data(repeating: 7, count: 32)) }
    func create() -> KeyLookup { .found(Data(repeating: 7, count: 32)) }
}
