// Owner: platform-ui-engineer (T-067). An idle frame must not wake the HUD or controls views.
import CoreContracts
import GameServices
import GameWorld
import Observation
import Testing
@testable import GameUI

@MainActor @Suite struct RedrawTests {
    /// Reads everything HUDView and ControlsView read from the model, runs `frames` idle frames, and counts how
    /// many times observation fired (one count per frame at most, since tracking is re-armed after each change).
    private func notifications(_ model: RunViewModel, frames: Int) -> Int {
        final class Counter: @unchecked Sendable { var n = 0 }   // onChange runs synchronously on the main actor here
        let counter = Counter()
        func arm() {
            withObservationTracking {
                _ = model.hud; _ = model.palette; _ = model.controlScale; _ = model.isPaused; _ = model.result
                _ = model.tutorial.highlight; _ = model.tutorial.isFinished; _ = model.tutorial.activeStep
                _ = model.accessibilitySteer
            } onChange: { counter.n += 1 }
        }
        for _ in 0..<frames {
            arm()
            model.frame(dt: 1 / 125)
        }
        return counter.n
    }

    private func make(tutorial: Bool) throws -> RunViewModel {
        RunViewModel(session: PreviewRunSession(hud: .previewRunning), tuning: try TestData.tuning(),
                     settings: SettingsModel(store: InMemorySaveStore()), tutorialEnabled: tutorial)
    }

    @Test func idleFramesDoNotNotifyObservers() throws {
        let n = notifications(try make(tutorial: true), frames: 100)
        #expect(n == 0, "observers woke on \(n) of 100 idle frames")
    }

    @Test func idleFramesAfterTutorialDoNotNotifyObservers() throws {
        let n = notifications(try make(tutorial: false), frames: 100)
        #expect(n == 0, "observers woke on \(n) of 100 idle frames")
    }

    @Test func startedTutorialStillNotifiesWhenItsPromptChanges() throws {
        let model = try make(tutorial: true)
        model.handle([.go], hud: .previewRunning)
        #expect(notifications(model, frames: 2) >= 1)   // step 1 prompt appears on the first frame
    }
}

@MainActor @Suite struct BackgroundStartTests {
    private func shell(active: Bool) throws -> Shell {
        let base = AppServices.slice(flags: .ninePlus)
        let services = AppServices(flags: .ninePlus, makeSaveStore: { _ in InMemorySaveStore() }, ads: base.ads,
                                   leaderboards: base.leaderboards, age: base.age,
                                   makeSession: { _ in PreviewRunSession(hud: .previewRunning) })
        let shell = Shell(config: try TestData.config(), settings: SettingsModel(store: InMemorySaveStore()),
                          services: services, feel: nil)
        shell.sceneIsActive = active
        return shell
    }

    private func loaded(_ shell: Shell) async throws -> RunViewModel {
        shell.startRun()
        for _ in 0..<500 where shell.screen != .run { try await Task.sleep(for: .milliseconds(10)) }
        return try #require(shell.run)
    }

    @Test func runLoadedWhileInactiveStartsPaused() async throws {
        let s = try shell(active: false)
        #expect(try await loaded(s).isPaused)
    }

    @Test func runLoadedWhileActiveIsNotPaused() async throws {
        let s = try shell(active: true)
        #expect(try await loaded(s).isPaused == false)
    }
}
