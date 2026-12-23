import CoreContracts
import GameServices
import GameWorld
import Testing
@testable import GameUI

@Suite struct InputProcessorTests {
    func make(auto: Bool = false) throws -> InputProcessor {
        InputProcessor(config: .init(try TestData.tuning().controls, autoThrottle: auto))
    }

    @Test func deadZoneGivesNoSteer() throws {
        var p = try make()
        p.drag(offsetPoints: 4)   // exactly the dead zone (controls.json: 4)
        #expect(p.frame(dt: 1 / 60).steerQ == 0)
        p.drag(offsetPoints: -3)
        #expect(p.frame(dt: 1 / 60).steerQ == 0)
    }

    @Test func fullLockAtConfiguredDistanceAndClamps() throws {
        var p = try make()
        p.drag(offsetPoints: 64)
        #expect(p.frame(dt: 1 / 60).steerQ == 127)
        p.drag(offsetPoints: -500)
        #expect(p.frame(dt: 1 / 60).steerQ == -127)
    }

    @Test func steerIsContinuousAcrossDeadZoneEdge() throws {
        let c = InputProcessor.Config(try TestData.tuning().controls, autoThrottle: false)
        #expect(InputProcessor.steerValue(offsetPoints: 4.0001, config: c) < 0.001)
        #expect(abs(InputProcessor.steerValue(offsetPoints: 34, config: c) - 0.5) < 1e-9)  // midway of 4...64
    }

    @Test func returnsToCentreOverConfiguredTime() throws {
        var p = try make()
        p.drag(offsetPoints: 64)
        _ = p.frame(dt: 1 / 60)
        p.endDrag()
        let half = p.frame(dt: 0.06)                       // half of 0.12 s
        #expect(abs(half.steer - 0.5) < 0.02)
        let centred = p.frame(dt: 0.07)
        #expect(centred.steerQ == 0)
    }

    @Test func returnWorksFromLeftToo() throws {
        var p = try make()
        p.drag(offsetPoints: -64); _ = p.frame(dt: 0.01); p.endDrag()
        #expect(p.frame(dt: 0.06).steer < -0.4)
        #expect(p.frame(dt: 0.2).steerQ == 0)
    }

    @Test func pedalsAndAutoThrottle() throws {
        var p = try make()
        #expect(p.frame(dt: 0.016).throttleQ == 0)
        p.setGas(true); #expect(p.frame(dt: 0.016).throttleQ == 255)
        p.setGas(false); p.setBrake(true)
        let b = p.frame(dt: 0.016)
        #expect(b.brakeQ == 255 && b.throttleQ == 0)

        var auto = try make(auto: true)
        #expect(auto.frame(dt: 0.016).throttleQ == 255)
        auto.setBrake(true)
        #expect(auto.frame(dt: 0.016).throttleQ == 0)      // brake still wins with auto-throttle
    }

    @Test func buttonsAreSingleTick() throws {
        var p = try make()
        p.tap(.reset)
        #expect(p.frame(dt: 0.016).buttons == .reset)
        #expect(p.frame(dt: 0.016).buttons.isEmpty)
    }

    @Test func badTimeStepsAndReleaseAll() throws {
        var p = try make()
        p.drag(offsetPoints: 64); p.setGas(true); _ = p.frame(dt: 0.016)
        p.endDrag()
        let before = p.frame(dt: .nan).steer
        #expect(before > 0.99)                             // NaN dt moved nothing
        p.releaseAll()
        #expect(p.frame(dt: 0.016) == .neutral)
    }

    @Test func nanDragIsTreatedAsCentre() throws {
        var p = try make()
        p.drag(offsetPoints: .nan)
        #expect(p.frame(dt: 0.016).steerQ == 0)
    }
}

@MainActor @Suite struct AccessibilitySteerTests {
    func make(auto: Bool = false) throws -> InputProcessor {
        InputProcessor(config: .init(try TestData.tuning().controls, autoThrottle: auto))
    }

    @Test func adjustableStepsClampAndCentre() throws {
        let model = RunViewModel(session: PreviewRunSession(), tuning: try TestData.tuning(),
                                 settings: SettingsModel(store: InMemorySaveStore()), tutorialEnabled: false)
        model.stepAccessibilitySteer(by: 1)
        #expect(model.accessibilitySteer == 1)
        model.stepAccessibilitySteer(by: 1)
        #expect(model.accessibilitySteer == 1)
        model.frame(dt: 0.016)
        #expect(model.session.input.steer > 0.9)
        model.stepAccessibilitySteer(by: -1); model.stepAccessibilitySteer(by: -1)
        #expect(model.accessibilitySteer == -1)
        model.setAccessibilitySteer(0)
        #expect(model.accessibilitySteer == 0)
    }

    @Test func pauseReleasesAccessibilitySteer() throws {
        let model = RunViewModel(session: PreviewRunSession(), tuning: try TestData.tuning(),
                                 settings: SettingsModel(store: InMemorySaveStore()), tutorialEnabled: false)
        model.setAccessibilitySteer(-1); model.gas(true)
        model.pause()
        #expect(model.accessibilitySteer == 0)
        #expect(!model.processor.isGasHeld)
    }

    @Test(arguments: [Double.nan, .infinity, -.infinity, 0, -1, -0.0])
    func badSensitivityBecomesStandard(bad: Double) {
        #expect(InputProcessor.clampedSensitivity(bad) == 1.0)
    }

    @Test func nonDefaultRangeFromTuningIsUsed() {
        let range = SensitivityRange(min: 0.7, max: 1.5, default: 1.1)
        #expect(InputProcessor.clampedSensitivity(1e308, range: range) == 1.5)
        #expect(InputProcessor.clampedSensitivity(0.01, range: range) == 0.7)
        #expect(InputProcessor.clampedSensitivity(.nan, range: range) == 1.1)
        // An invalid range (inverted) falls back to the shipped one rather than trapping.
        #expect(InputProcessor.clampedSensitivity(5, range: SensitivityRange(min: 3, max: 1, default: 2)) == 2.0)
        #expect(InputProcessor.sensitivityRange == 0.5...2.0 && InputProcessor.standardSensitivity == 1.0)
    }

    @Test func hugeAndTinySensitivityClamp() {
        #expect(InputProcessor.clampedSensitivity(1e308) == 2.0)
        #expect(InputProcessor.clampedSensitivity(1e-308) == 0.5)
        #expect(InputProcessor.clampedSensitivity(1.25) == 1.25)
    }

    @Test func steerStaysFiniteAndInRangeWithHostileConfig() throws {
        var p = try make()
        for bad in [Double.nan, 1e308, -1e308, .infinity, 0] {
            p.config.sensitivity = bad   // bypasses the setter on purpose: steerValue must re-clamp
            p.drag(offsetPoints: 40)
            let steer = p.frame(dt: 1 / 60).steer
            #expect(steer.isFinite && abs(steer) <= 1)
        }
        p.setSensitivity(.nan)
        #expect(p.config.sensitivity == 1.0)
        p.setSensitivity(1e308)
        #expect(p.config.sensitivity == 2.0)
    }

    @Test func sensitivityScalesSteerAfterTheDeadZone() throws {
        var p = try make()
        p.drag(offsetPoints: 34)   // (34-4)/(64-4) = 0.5 at sensitivity 1
        p.setSensitivity(1.0); let base = p.frame(dt: 1 / 60).steer
        p.setSensitivity(1.5); let quick = p.frame(dt: 1 / 60).steer
        #expect(abs(base - 0.5) < 0.01 && abs(quick - 0.75) < 0.01)
    }
}
