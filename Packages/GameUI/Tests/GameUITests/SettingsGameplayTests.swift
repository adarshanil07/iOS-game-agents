// Owner: platform-ui-engineer. T-104: assists, steering and graphics settings persist and reach the session.
import CoreContracts
import Foundation
import GameServices
import GameWorld
import Observation
import Testing
@testable import GameUI

@MainActor @Observable
private final class RecordingSession: RunSessionDriving {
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

    @Test func graphicsChoiceCallsSetQualityWithResolvedTier() {
        let session = RecordingSession()
        var s = PlayerSettings.defaults
        QualityApplier.apply(s, to: session, deviceTier: .high)
        s.graphicsQuality = .low
        QualityApplier.apply(s, to: session, deviceTier: .high)
        s.graphicsQuality = .high; s.reduceMotion = true
        QualityApplier.apply(s, to: session, deviceTier: .low, thermalDowngrade: true)
        #expect(session.qualities.map(\.tier) == [.high, .low, .low])
        #expect(session.qualities[2].reduceMotion && !session.qualities[2].motionBlurEnabled)
    }

    @Test func sensitivityNamesAreDistinct() {
        let names = SteeringOptions.fallback.sensitivities.map(SteeringOptions.sensitivityName)
        #expect(Set(names).count == names.count)
    }
}
