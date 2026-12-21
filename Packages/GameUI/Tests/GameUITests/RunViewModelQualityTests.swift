// Owner: platform-ui-engineer. RunViewModel's quality, thermal and Reduce Motion paths, and button steering.
import CoreContracts
import Foundation
import GameServices
import GameWorld
import Testing
@testable import GameUI

@MainActor private final class ThermalBox { var state = ProcessInfo.ThermalState.nominal }

@Suite @MainActor struct RunViewModelQualityTests {
    private func make(_ session: RecordingSession, tier: RenderQuality.Tier = .high) throws -> RunViewModel {
        try RunViewModel(session: session, tuning: TestData.tuning(), settings: SettingsModel(store: InMemorySaveStore()),
                         tutorialEnabled: false, deviceTier: tier)
    }

    @Test func startSendsOneQualityAndAnUnchangedOneIsSkipped() throws {
        let session = RecordingSession()
        let model = try make(session)
        #expect(session.qualities.count == 1)
        model.refreshQuality(); model.refreshQuality()
        #expect(session.qualities.count == 1)
        model.settings.values.graphicsQuality = .low
        model.refreshQuality()
        #expect(session.qualities.count == 2 && session.qualities[1].tier == .low)
    }

    @Test func hotAtSeriousAndCriticalBackOnlyAtNominal() throws {
        let session = RecordingSession()
        let model = try make(session)
        model.updateThermal(.fair)
        #expect(!model.thermalDowngrade && session.qualities.count == 1)
        model.updateThermal(.serious)
        #expect(model.thermalDowngrade && session.qualities.last?.tier == .low)
        model.updateThermal(.fair)
        #expect(model.thermalDowngrade && session.qualities.count == 2)   // fair does not flicker it back
        model.updateThermal(.critical)
        #expect(model.thermalDowngrade && session.qualities.count == 2)
        model.updateThermal(.nominal)
        #expect(!model.thermalDowngrade && session.qualities.last?.tier == .high && session.qualities.count == 3)
    }

    @Test func systemReduceMotionReachesTheSessionOnceAndOnlyOnChange() throws {
        let session = RecordingSession()
        let model = try make(session)
        model.setSystemReduceMotion(true)
        #expect(model.systemReduceMotion && session.qualities.count == 2 && session.qualities[1].reduceMotion)
        model.setSystemReduceMotion(true)
        #expect(session.qualities.count == 2)
        model.setSystemReduceMotion(false)
        #expect(session.qualities.count == 3 && !session.qualities[2].reduceMotion)
    }

    @Test func frameTakesTheThermalReadingOncePerSecond() throws {
        let session = RecordingSession()
        let model = try make(session)
        let box = ThermalBox()
        model.thermalState = { box.state }
        box.state = .serious
        model.frame(dt: 0.016)                       // first frame polls straight away
        #expect(model.thermalDowngrade)
        box.state = .nominal
        model.frame(dt: 0.5)                         // 0.5 s since the poll: no read yet
        #expect(model.thermalDowngrade)
        model.frame(dt: 0.6)                         // past 1 s: read again
        #expect(!model.thermalDowngrade)
    }

    @Test func buttonSteerRampsToLockAndReturnsAfterRelease() throws {
        var p = InputProcessor(config: .init(fullLockDragPoints: 64, deadZonePoints: 4, recentreOnRelease: true,
                                             returnToCentreSeconds: 0.12, autoThrottle: false))
        p.setSteerButton(1)
        let half = p.frame(dt: 0.125).steer
        #expect(abs(half - 0.5) < 0.05)
        #expect(p.frame(dt: 0.5).steer == 1)
        p.setSteerButton(0)
        #expect(p.frame(dt: 0.06).steer > 0)
        #expect(p.frame(dt: 0.2).steer == 0)
    }

    @Test func savedSchemeSwitchesTheControlsAndTiltFallsBackToDrag() throws {
        let model = try make(RecordingSession())
        #expect(model.steeringScheme == "dragSteer" && !model.usesSteerButtons)
        model.settings.values.steeringPreset.scheme = "buttonSteer"
        #expect(model.usesSteerButtons)
        model.settings.values.steeringPreset.scheme = "tilt"
        #expect(model.steeringScheme == "dragSteer")
        model.settings.values.steeringPreset.scheme = "buttonSteer"
        model.steerButton(-1, held: true)
        model.frame(dt: 0.5)
        #expect(model.session.input.steer < -0.9)
        model.pause()
        model.resume()
        model.frame(dt: 0.1)
        #expect(model.session.input.steer == 0)
    }

    @Test func releasingOneOfTwoHeldSteerButtonsAppliesTheOther() throws {
        let model = try make(RecordingSession())
        model.settings.values.steeringPreset.scheme = "buttonSteer"
        model.steerButton(-1, held: true)
        model.steerButton(1, held: true)
        model.frame(dt: 0.5)
        #expect(abs(model.session.input.steer) < 0.01)
        model.steerButton(-1, held: false)
        model.frame(dt: 0.5)
        #expect(model.session.input.steer > 0.9)
    }
}
