import CoreContracts
import GameServices
import GameWorld
import Testing
@testable import GameUI

@Suite struct TutorialControllerTests {
    func make() throws -> TutorialController { TutorialController(tuning: try TestData.tuning().tutorial) }
    func obs(speed: Double = 0, steer: Double = 0, brake: Bool = false, traffic: Double? = nil,
             camera: Double? = nil, over: Bool = false) -> TutorialObservation {
        TutorialObservation(speedMps: speed, steerAbs: steer, brake: brake, trafficAheadWithinMetres: traffic,
                            cameraDistanceMetres: camera, overTolerance: over)
    }

    @Test func nothingBeforeGo() throws {
        var t = try make()
        t.update(dt: 1, obs())
        #expect(t.activeStep == nil)
        t.handle([.go])
        t.update(dt: 0.016, obs())
        #expect(t.activeStep?.id == "gas")
        #expect(t.highlight == "gasPedal")
    }

    @Test func stepsRunInOrderToCompletion() throws {
        var t = try make()
        t.handle([.go]); t.update(dt: 0.1, obs())
        t.update(dt: 0.1, obs(speed: 11))                       // gas done
        #expect(t.activeStep == nil)                            // steer waits 2 s
        t.update(dt: 2.0, obs(speed: 11))
        #expect(t.activeStep?.id == "steer")
        for _ in 0..<40 { t.update(dt: 0.02, obs(speed: 11, steer: 0.8)) }   // 0.8 s above 0.5
        #expect(t.activeStep?.id != "steer")
        t.update(dt: 0.1, obs(speed: 11, traffic: 40))
        #expect(t.activeStep?.id == "nearMiss")
        t.handle([.nearMiss(.init(vehicle: VehicleID(5), gapMetres: 0.5, points: 10, chain: 1, multiplier: 1))])
        t.update(dt: 0.1, obs(speed: 11, camera: 250))
        #expect(t.activeStep?.id == "camera")
        t.update(dt: 0.1, obs(speed: 30, camera: 100, over: true))
        #expect(t.activeStep?.id == "brake")                    // step 4b
        #expect(t.highlight == "brakePedal")
        t.handle([.cameraPassed("c")])
        t.update(dt: 0.1, obs(speed: 20))
        #expect(t.activeStep == nil)
        #expect(t.isFinished)
    }

    @Test func onlyCameraPassedEndsTheCameraStep() throws {
        var t = try make()
        t.handle([.go, .nearMiss(.init(vehicle: VehicleID(5), gapMetres: 0.5, points: 10, chain: 1, multiplier: 1))])
        t.update(dt: 0.1, obs(speed: 12)); t.update(dt: 2.0, obs(speed: 12))
        for _ in 0..<40 { t.update(dt: 0.02, obs(speed: 12, steer: 0.8)) }
        t.update(dt: 0.1, obs(speed: 12, camera: 250))
        #expect(t.activeStep?.id == "camera")
        t.handle([.cameraFlash("c"), .cameraPassedLegally("c")])   // an outcome alone is not the end of the pass
        t.update(dt: 0.1, obs(speed: 12, camera: 250))
        #expect(t.activeStep?.id == "camera")
        t.handle([.cameraPassed("c")])
        t.update(dt: 0.1, obs(speed: 12))
        #expect(t.isFinished)
    }

    @Test func steerTimesOutAfter15Seconds() throws {
        var t = try make()
        t.handle([.go]); t.update(dt: 0.1, obs(speed: 11)); t.update(dt: 2.0, obs(speed: 11))
        #expect(t.activeStep?.id == "steer")
        t.update(dt: 15.1, obs(speed: 11))
        #expect(t.activeStep?.id != "steer")
    }

    @Test func actionDoneBeforePromptCompletesSilently() throws {
        var t = try make()
        t.handle([.go, .nearMiss(.init(vehicle: VehicleID(5), gapMetres: 0.5, points: 10, chain: 1, multiplier: 1))])
        t.update(dt: 0.1, obs(speed: 12))
        t.update(dt: 2.0, obs(speed: 12))
        for _ in 0..<40 { t.update(dt: 0.02, obs(speed: 12, steer: 0.9)) }
        t.update(dt: 0.1, obs(speed: 12, traffic: 30))
        #expect(t.activeStep?.id != "nearMiss")                 // already done, never prompted
    }

    @Test func skipEndsAtOnce() throws {
        var t = try make()
        t.handle([.go]); t.update(dt: 0.1, obs())
        t.skip()
        #expect(t.isFinished && t.activeStep == nil)
        t.update(dt: 1, obs())
        #expect(t.activeStep == nil)
    }

    @Test func promptsAreShortEnough() throws {
        let tut = try TestData.tuning().tutorial
        for s in tut.steps { #expect(s.prompt.split(separator: " ").count <= tut.promptMaxWords) }
    }
}

@Suite struct TuningTests {
    @Test func allUIFilesDecode() throws {
        let t = try TestData.tuning()
        #expect(t.controls.pedals.sizeScaleOptions.contains(t.controls.pedals.defaultSizeScale))
        #expect(t.hud.colourBlindModes.contains("off"))
        #expect(t.tutorial.steps.map(\.id) == ["gas", "steer", "nearMiss", "camera", "brake"])
        #expect(t.mphToMps > 0.44 && t.mphToMps < 0.45)
    }

    @Test func missingFileFailsClosed() {
        #expect(throws: DataError.self) { try UITuning.load(TuningLoader(source: .inMemory([:]))) }
    }
}

@MainActor @Suite struct RunViewModelTests {
    func make(tutorial: Bool = true) throws -> (RunViewModel, PreviewRunSession, SettingsModel) {
        let session = PreviewRunSession(hud: .previewRunning)
        let settings = SettingsModel(store: InMemorySaveStore())
        let model = RunViewModel(session: session, tuning: try TestData.tuning(), settings: settings, tutorialEnabled: tutorial)
        return (model, session, settings)
    }

    @Test func frameWritesProcessedInputToSession() throws {
        let (m, s, _) = try make()
        m.gas(true); m.drag(64)
        m.frame(dt: 1 / 60)
        #expect(s.input.throttleQ == 255 && s.input.steerQ == 127)
    }

    @Test func pausingStopsInputAndReleasesControls() throws {
        let (m, s, _) = try make()
        m.gas(true); m.frame(dt: 0.016)
        m.pause()
        #expect(s.isPaused)
        s.input = .neutral
        m.frame(dt: 0.016)
        #expect(s.input == .neutral)                            // no input while paused
        m.resume()
        m.frame(dt: 0.016)
        #expect(s.input.throttleQ == 0)                         // gas was released by pause
    }

    @Test func restartAndQuitGoToSession() throws {
        let (m, s, _) = try make()
        m.restartSameRun(); m.quit()
        #expect(s.restartCount == 1 && s.quitCount == 1)
    }

    @Test func eventsReachTheTutorial() throws {
        let (m, s, _) = try make()
        s.hud = .make(phase: .running, speedMps: 0, limit: 50, driven: 1, points: 0, chain: 0, camera: nil)
        s.emit([.go])
        m.frame(dt: 0.016)
        #expect(m.tutorial.activeStep?.id == "gas")
    }

    @Test func countdownAndGoDisplay() throws {
        let (m, s, _) = try make()
        s.hud = .previewCountdown
        #expect(m.countdownNumber == 3)                         // 2.4 s left shows 3
        #expect(!m.showsGo)
        s.hud = .previewRunning
        #expect(m.countdownNumber == nil)
    }

    @Test func controlScaleSnapsToAllowedOptions() throws {
        let (m, _, settings) = try make()
        settings.values.controlScale = 1.3
        #expect([1.2, 1.4].contains(m.controlScale))
        settings.values.controlScale = 7
        #expect(m.controlScale == 1.4)
    }

    @Test func settingsPersistThroughSaveStore() async throws {
        let store = InMemorySaveStore()
        let settings = SettingsModel(store: store)
        settings.values.reduceMotion = true
        settings.values.colourBlindMode = "deuteranopia"
        settings.markTutorialCompleted()
        try await Task.sleep(for: .milliseconds(200))
        let loaded = await store.load(starterCar: "nippy")
        #expect(loaded.save.settings.reduceMotion && loaded.save.settings.colourBlindMode == "deuteranopia")
        #expect(loaded.save.tutorialCompleted)

        let again = SettingsModel(store: store)
        await again.load(validModes: ["off", "deuteranopia"])
        #expect(again.values.colourBlindMode == "deuteranopia" && again.tutorialCompleted)
    }

    @Test func unknownSavedColourModeFallsBackToOff() async throws {
        var save = SaveGame.fresh(starterCar: "nippy")
        save.settings.colourBlindMode = "bogus"
        let settings = SettingsModel(store: InMemorySaveStore(initial: save))
        await settings.load(validModes: ["off"])
        #expect(settings.values.colourBlindMode == "off")
    }

    @Test func reduceMotionIsInGameOrSystem() {
        let s = SettingsModel(store: InMemorySaveStore())
        #expect(!s.reduceMotion(system: false)); #expect(s.reduceMotion(system: true))
        s.values.reduceMotion = true
        #expect(s.reduceMotion(system: false))
    }
}
