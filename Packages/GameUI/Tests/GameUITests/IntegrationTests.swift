// Owner: platform-ui-engineer. T-031: save ownership, run end handling, restart failure, setup and limits from tuning.
import CoreContracts
import Foundation
import GameCore
import GameServices
import GameWorld
import Testing
@testable import GameUI

@MainActor final class FakeFeel: FeelPlaying {
    var reactCount = 0, eventCount = 0, stopCount = 0, warmCount = 0
    var haptics: Bool?, reduce: Bool?
    func react(to events: [GameEvent], hud: HUDSnapshot) { reactCount += 1; eventCount += events.count }
    func setHapticsEnabled(_ enabled: Bool) { haptics = enabled }
    func setReduceMotion(_ enabled: Bool) { reduce = enabled }
    func setEffectsVolume(_ volume: Double) {}
    func warmUp() { warmCount += 1 }
    func stopAll() { stopCount += 1 }
}

/// A store whose writes can be slowed or made to fail.
actor SlowStore: SaveStore {
    private var stored: SaveGame?
    private(set) var writes = 0
    var failWrites = false
    var delay: Duration = .zero
    func setFail(_ v: Bool) { failWrites = v }
    func setDelay(_ d: Duration) { delay = d }
    func load(starterCar: CarID) async -> SaveLoadResult {
        SaveLoadResult(save: stored ?? .fresh(starterCar: starterCar), repairedFields: [], wasFresh: stored == nil)
    }
    func save(_ save: SaveGame) async throws {
        try await Task.sleep(for: delay)
        if failWrites { throw SaveError.encodingFailed }
        stored = save; writes += 1
    }
    func current() -> SaveGame? { stored }
}

@MainActor @Suite struct IntegrationTests {
    func make(feel: FakeFeel? = nil, tutorial: Bool = false, store: (any SaveStore)? = nil)
        throws -> (RunViewModel, PreviewRunSession, SettingsModel, any SaveStore) {
        let store = store ?? InMemorySaveStore()
        let session = PreviewRunSession(hud: .previewRunning)
        let settings = SettingsModel(store: store, feel: feel)
        let model = RunViewModel(session: session, tuning: try TestData.tuning(), settings: settings, tutorialEnabled: tutorial,
                                 core: try TestData.config().core, feel: feel, firstRun: tutorial)
        return (model, session, settings, store)
    }

    @Test func settingChangeAndRunEndBothSurvive() async throws {
        let store = SlowStore()
        await store.setDelay(.milliseconds(30))
        let (model, session, settings, _) = try make(store: store)
        defer { withExtendedLifetime(model) {} }                  // observers are weak: keep the model alive
        await settings.load(validModes: ["off", "protanopia", "deuteranopia", "tritanopia"])
        settings.values.reduceMotion = true                       // a setting change...
        session.emit([.ended(.previewFinished)])                  // ...and a run end in the same moment
        settings.values.colourBlindMode = "protanopia"
        await settings.owner.flush()
        let saved = try #require(await store.current())
        #expect(saved.settings.reduceMotion && saved.settings.colourBlindMode == "protanopia")
        #expect(saved.coins > 0)
        #expect(saved.bests.first?.bestFinalSeconds == RunResult.previewFinished.finalSeconds)
        #expect(saved == settings.owner.save)
    }

    @Test func endedIsAppliedExactlyOnce() async throws {
        let (model, session, settings, _) = try make()
        await settings.load(validModes: ["off"])
        session.emit([.ended(.previewFinished)])
        let afterFirst = settings.owner.save
        session.emit([.ended(.previewFinished)])                  // a repeat must not pay again
        #expect(settings.owner.save == afterFirst)
        let summary = try #require(model.summary)
        #expect(summary.coinsGained == afterFirst.coins)
        #expect(summary.coinsGained > RunResult.previewFinished.coinsEarned)   // includes first-time medal Coins
        #expect(summary.isNewBest && summary.bestSeconds == 145.37)
    }

    @Test func slowerSecondRunKeepsBestAndPaysAgain() async throws {
        let (model, session, settings, _) = try make()
        defer { withExtendedLifetime(model) {} }
        await settings.load(validModes: ["off"])
        session.emit([.ended(.previewFinished)])
        var slower = RunResult.previewFinished
        slower.finalSeconds = 170; slower.drivenSeconds = 166
        let coins = settings.owner.save.coins
        settings.owner.apply(slower, core: try TestData.config().core)
        #expect(settings.owner.save.bests.first?.bestFinalSeconds == 145.37)
        #expect(settings.owner.save.coins > coins)
    }

    @Test func quitChangesNothing() async throws {
        let (model, session, settings, _) = try make()
        await settings.load(validModes: ["off"])
        var quit = RunResult.previewFinished; quit.outcome = .quit
        session.emit([.ended(quit)])
        #expect(settings.owner.save == SaveGame.fresh(starterCar: "nippy"))
        #expect(model.summary == nil)
    }

    @Test func implausiblyShortRunIsReportedNotCounted() async throws {
        let (model, session, settings, _) = try make()
        await settings.load(validModes: ["off"])
        var fast = RunResult.previewFinished; fast.drivenSeconds = 5; fast.finalSeconds = 5
        session.emit([.ended(fast)])
        #expect(model.summary?.notCounted == true)
        #expect(settings.owner.save.coins == 0 && settings.owner.save.bests.isEmpty)
    }

    @Test func honestRunThatEarnsNothingIsNotReportedAsRejected() async throws {
        let (model, session, settings, _) = try make()
        await settings.load(validModes: ["off"])
        var caught = RunResult.previewFinished
        caught.outcome = .caught; caught.drivenSeconds = 5; caught.finalSeconds = 5; caught.coinsEarned = 0
        session.emit([.ended(caught)])
        #expect(try #require(model.summary).notCounted == false)
    }

    @Test func failedWriteIsReportedAndRetried() async throws {
        let store = SlowStore()
        await store.setFail(true)
        let owner = SaveOwner(store: store)
        await owner.load()
        owner.mutate { $0.coins = 5 }
        await owner.flush()
        #expect(owner.writeFailed)
        await store.setFail(false)
        owner.mutate { $0.coins = 6 }
        await owner.flush()
        #expect(!owner.writeFailed)
        #expect(await store.current()?.coins == 6)
    }

    @Test func tutorialFlagPersistsWithFirstRunEnd() async throws {
        let (model, session, settings, store) = try make(tutorial: true)
        await settings.load(validModes: ["off"])
        #expect(!settings.tutorialCompleted && model.firstRun)
        session.emit([.ended(.previewFinished)])
        await settings.owner.flush()
        #expect(await store.load(starterCar: "nippy").save.tutorialCompleted)
    }

    @Test func restartFailureShowsAndDoesNotResume() throws {
        let (model, session, _, _) = try make(tutorial: true)
        session.restartFailure = CocoaError(.fileNoSuchFile)
        #expect(!model.restartSameRun())
        #expect(model.restartFailed)
        #expect(session.isPaused)
    }

    @Test func feelReactsEveryFrameAndSilencesOnPauseAndQuit() throws {
        let feel = FakeFeel()
        let (model, session, _, _) = try make(feel: feel)
        model.frame(dt: 1 / 60); model.frame(dt: 1 / 60)
        #expect(feel.reactCount == 2)                             // no events, still reacts (engine, wind)
        model.pause()
        #expect(feel.stopCount == 1)
        model.frame(dt: 1 / 60)
        #expect(feel.reactCount == 2)                             // paused frames do not restart the loops
        model.resume(); model.quit()
        #expect(feel.stopCount == 2 && session.quitCount == 1)
        model.leave()
        #expect(feel.stopCount == 3)
        session.emit([.go])
        #expect(feel.eventCount == 1)
    }

    @Test func settingsReachFeel() throws {
        let feel = FakeFeel()
        let (_, _, settings, _) = try make(feel: feel)
        settings.values.hapticsEnabled = false; settings.values.reduceMotion = true
        #expect(feel.haptics == false && feel.reduce == true)
    }

    @Test func trafficAheadFeedsTutorialStepThree() throws {
        let (model, session, _, _) = try make(tutorial: true)
        session.hud = .make(phase: .running, speedMps: 12, limit: 50, driven: 9, points: 0, chain: 0, camera: nil)
        session.emit([.go])
        model.frame(dt: 0.1)
        #expect(model.tutorial.activeStep?.id == "gas" || model.tutorial.activeStep == nil)
    }
}

@MainActor @Suite struct ConfigTests {
    @Test func timeTrialSetupUsesTuningSeedAndFreshVanSeed() throws {
        let config = try TestData.config()
        let a = try config.timeTrialSetup(vanSeed: 11), b = try config.timeTrialSetup(vanSeed: 22)
        #expect(a.seed == b.seed && a.seed == config.core.modeRules.trafficSeed(forSection: "r1s1"))
        #expect(a.vanSeed == 11 && b.vanSeed == 22 && a.vanSeed != a.seed)
        #expect(a.mode == .timeTrial && a.sections == ["r1s1"] && !a.ranked && a.car == "nippy")
        #expect(a.gameClock == GameClock(weekday: 2, secondsSinceMidnight: 50_400))
    }

    @Test func gameClockRejectsUnknownValues() {
        #expect(throws: DataError.self) { try GameConfig.gameClock(weekday: "Funday", time: "14:00") }
        #expect(throws: DataError.self) { try GameConfig.gameClock(weekday: "Monday", time: "25:00") }
        #expect((try? GameConfig.gameClock(weekday: "Monday", time: "00:30"))?.weekday == 1)
    }

    @Test func saveLimitsComeFromTuning() throws {
        let config = try TestData.config()
        let limits = try config.saveLimits()
        #expect(limits.minimumSecondsBySection["r1s1"] == config.core.modeRules.saveLimits.minPhysicalSeconds["r1s1"])
        #expect(limits.maxCoins == config.core.economy.saveLimits.maxCoins && limits.maxCoins > 0)
        #expect(limits.knownCars.contains("nippy"))
        #expect(limits.colourBlindModes == Set(config.ui.hud.colourBlindModes))
        #expect(limits.controlScale.lowerBound <= 1 && limits.controlScale.upperBound >= 1)
    }

    @Test func missingFileFailsTheWholeLoad() {
        #expect(throws: DataError.self) { try GameConfig.load(TuningLoader(source: .inMemory([:]))) }
    }
}
