// Owner: platform-ui-engineer. T-104: assists, steering and graphics settings persist and reach the session.
import CoreContracts
import Foundation
import GameServices
import GameWorld
import Observation
import Testing
@testable import GameUI

@MainActor @Observable
final class RecordingSession: RunSessionDriving {
    var hud: HUDSnapshot = .previewRunning
    var input: PlayerInput = .neutral
    var isPaused = false
    var result: RunResult?
    @ObservationIgnored var qualities: [RenderQuality] = []
    func restart() {}
    func quit() {}
    func addObserver(_ observer: any GameEventObserver) {}
    func setQuality(_ quality: RenderQuality) { qualities.append(quality) }
}

@Suite @MainActor struct SettingsGameplayTests {
    @Test func fallbackMatchesControlsJson() throws {
        let loaded = try TuningLoader(source: .directory(TestData.tuningURL)).load(SteeringOptions.self)
        #expect(loaded == SteeringOptions.fallback)
    }

    @Test func presetNamesMapToCasualStandardPro() {
        #expect(DrivingAssists.Preset.allCases.map(SteeringOptions.assistsName) == ["Full", "Some", "Off"])
    }

    @Test func eachChangePersistsThroughTheSaveStore() async {
        let store = InMemorySaveStore()
        let model = SettingsModel(store: store)
        await model.load(validModes: ["off"])
        model.values.assists = DrivingAssists.Preset.pro.assists
        model.values.steeringPreset = SteeringPreset(scheme: "tilt", sensitivity: 1.25)
        model.values.graphicsQuality = .low
        await model.owner.flush()
        let saved = await store.load(starterCar: "nippy").save.settings
        #expect(saved.assists == DrivingAssists.off && saved.assists.preset == .pro)
        #expect(saved.steeringPreset == SteeringPreset(scheme: "tilt", sensitivity: 1.25))
        #expect(saved.graphicsQuality == .low)
    }

    @Test func customAssistMixHasNoPreset() {
        var mix = DrivingAssists.Preset.casual.assists
        mix.abs = .off
        #expect(mix.preset == nil)
    }

    @Test func viewModelPassesResolvedTierToTheSession() throws {
        let session = RecordingSession()
        let settings = SettingsModel(store: InMemorySaveStore())
        let model = RunViewModel(session: session, tuning: try TestData.tuning(), settings: settings, tutorialEnabled: false,
                                 deviceTier: .high)
        settings.values.graphicsQuality = .low
        model.refreshQuality()
        settings.values.graphicsQuality = .high; settings.values.reduceMotion = true
        model.deviceTier = .low
        model.updateThermal(.serious)
        #expect(session.qualities.map(\.tier) == [.high, .low, .low])
        #expect(session.qualities[2].reduceMotion && !session.qualities[2].motionBlurEnabled)
    }

    @Test func workingSchemesAreOfferedAndTiltFallsBackWhenUnavailable() {
        #expect(SteeringOptions.supportedSchemes == ["dragSteer", "buttonSteer", "tilt"])
        #expect(SteeringOptions.effectiveScheme("tilt", tiltAvailable: true) == "tilt")
        #expect(SteeringOptions.effectiveScheme("tilt", tiltAvailable: false) == "dragSteer")
        #expect(SteeringOptions.tiltUnavailableNote == "This device has no motion sensors, so Tilt steers by drag instead.")
        #expect(SteeringOptions.effectiveScheme("buttonSteer") == "buttonSteer")
    }

    @Test func offListValuesGetARowInThePicker() {
        #expect(GameplaySettingsSections.choices([0.8, 1.0, 1.25], including: 1.1) == [0.8, 1.0, 1.25, 1.1])
        #expect(GameplaySettingsSections.choices([0.8, 1.0], including: 1.0) == [0.8, 1.0])
        #expect(GameplaySettingsSections.choices(["dragSteer"], including: "gone") == ["dragSteer", "gone"])
    }

    @Test func gameConfigPassesSteeringOptionsToSaveLimits() throws {
        let config = try GameConfig.load(TuningLoader(source: .directory(TestData.tuningURL)))
        let limits = try config.saveLimits()
        #expect(limits.steeringSchemes == Set(config.steering.schemes) && config.steering == SteeringOptions.fallback)
        #expect(limits.sensitivityOptions == config.steering.sensitivities)
    }

    @Test func deviceTierFollowsMemory() {
        #expect(QualityApplier.detectDeviceTier(physicalMemoryBytes: 4 << 30, model: "arm64", rule: .fallback) == .low)
        #expect(QualityApplier.detectDeviceTier(physicalMemoryBytes: 8 << 30, model: "arm64", rule: .fallback) == .high)
    }

    @Test func deviceTierRuleComesFromTuning() throws {
        let rule = try TuningLoader(source: .directory(TestData.tuningURL)).load(DeviceTierRule.self)
        #expect(rule.deviceTier.highTierModels.contains("iPhone17,1"))
        // Unchanged for today's values: memory alone decides on the simulator ("arm64"), listed phones have 8 GB.
        #expect(QualityApplier.detectDeviceTier(physicalMemoryBytes: 4 << 30, model: "arm64", rule: rule) == .low)
        #expect(QualityApplier.detectDeviceTier(physicalMemoryBytes: 8 << 30, model: "arm64", rule: rule) == .high)
        #expect(QualityApplier.detectDeviceTier(physicalMemoryBytes: 8 << 30, model: "iPhone17,1", rule: .fallback) == .high)
        // Non-default: a listed model is high with little memory; a raised threshold keeps 8 GB low.
        #expect(QualityApplier.detectDeviceTier(physicalMemoryBytes: 4 << 30, model: "iPhone17,1", rule: rule) == .high)
        let strict = DeviceTierRule(highTierModels: [], minPhysicalMemoryGBForHigh: 12)
        #expect(QualityApplier.detectDeviceTier(physicalMemoryBytes: 8 << 30, model: "arm64", rule: strict) == .low)
    }

    @Test func sensitivityNamesAreDistinct() {
        let names = SteeringOptions.fallback.sensitivities.map(SteeringOptions.sensitivityName)
        #expect(Set(names).count == names.count)
    }
}
