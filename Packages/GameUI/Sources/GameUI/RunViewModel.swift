// Owner: platform-ui-engineer. Connects a `RunSessionDriving` to the touch controls, tutorial and screens.
import CoreContracts
import GameCore
import GameServices
import GameWorld
import Observation
import SwiftUI

/// What a finished run changed in the save, for the results screen.
public struct RunSummary: Equatable, Sendable {
    /// Coins added to the save: the payout plus first-time medal Coins (never the payout alone).
    public var coinsGained: Int
    public var totalCoins: Int
    public var bestSeconds: Double?
    public var isNewBest: Bool
    /// True when the run paid and saved nothing (for example an impossibly short time). Shown, never silent.
    public var notCounted: Bool
}

@MainActor @Observable
public final class RunViewModel: GameEventObserver {
    public let session: any RunSessionDriving
    public let tuning: UITuning
    public let settings: SettingsModel
    /// Touch state. No view reads it, so it stays out of observation (it changes on every frame).
    @ObservationIgnored public private(set) var processor: InputProcessor
    /// The tutorial state machine. Views read only `highlight`, `isFinished` and `activeStep`, so observers are
    /// told only when one of those changes, not on every frame the tutorial advances its timers.
    public private(set) var tutorial: TutorialController {
        get { access(keyPath: \.tutorial); return storedTutorial }
        set {
            if Self.shown(newValue) != Self.shown(storedTutorial) {
                withMutation(keyPath: \.tutorial) { storedTutorial = newValue }
            } else {
                storedTutorial = newValue
            }
        }
    }
    @ObservationIgnored private var storedTutorial: TutorialController
    private struct TutorialShown: Equatable { var id: String?; var prompt: String?; var highlight: String?; var finished: Bool }
    private static func shown(_ t: TutorialController) -> TutorialShown {
        TutorialShown(id: t.activeStep?.id, prompt: t.activeStep?.prompt, highlight: t.highlight, finished: t.isFinished)
    }
    public var showSettings = false
    /// Set once, when `.ended` arrives for a run that is not a quit.
    public private(set) var summary: RunSummary?
    /// Set when `restart()` failed: the screen offers only a way back to the menu.
    public private(set) var restartFailed = false
    /// Shown for a moment after the countdown reaches zero.
    public private(set) var goVisibleUntilDriven: Double = 0.8

    /// True when this run started as the first-launch run with the tutorial.
    public let firstRun: Bool
    private let core: CoreTuning?
    private let feel: (any FeelPlaying)?
    private var endApplied = false
    @ObservationIgnored private var lastInput: PlayerInput = .neutral
    /// VoiceOver / Switch Control steering: -1 left, 0 centre, 1 right. Held until changed or released.
    public private(set) var accessibilitySteer = 0

    /// `core` is needed to apply results to the save; without it (previews, input tests) a run changes nothing.
    public init(session: any RunSessionDriving, tuning: UITuning, settings: SettingsModel, tutorialEnabled: Bool,
                core: CoreTuning? = nil, feel: (any FeelPlaying)? = nil, firstRun: Bool = false) {
        self.firstRun = firstRun
        self.session = session; self.tuning = tuning; self.settings = settings; self.core = core; self.feel = feel
        processor = InputProcessor(config: .init(tuning.controls, autoThrottle: tuning.controls.autoThrottle.defaultOn))
        var t = TutorialController(tuning: tuning.tutorial)
        if !tutorialEnabled { t.skip() }
        storedTutorial = t
        session.addObserver(self)
    }

    // MARK: Derived screen state

    public var hud: HUDSnapshot { session.hud }
    public var result: RunResult? { session.result }
    public var isPaused: Bool { session.isPaused }
    public var isOverLimit: Bool { tuning.tolerance.isOver(speedMph: hud.speedMph, limitMph: hud.limitMph) }
    public var palette: HUDPalette {
        HUDPalette(tuning: tuning.hud, mode: settings.values.colourBlindMode)
            ?? HUDPalette(tuning: tuning.hud, mode: "off")!  // "off" is validated when tuning loads
    }
    /// Whole seconds left on the countdown display, or nil outside it.
    public var countdownNumber: Int? {
        if case .countdown(let s) = hud.phase { return max(Int(s.rounded(.up)), 1) }
        return nil
    }
    public var showsGo: Bool {
        if case .running = hud.phase { return hud.drivenSeconds < goVisibleUntilDriven }
        return false
    }
    public var controlScale: Double {
        let options = tuning.controls.pedals.sizeScaleOptions
        let want = settings.values.controlScale
        return options.min { abs($0 - want) < abs($1 - want) } ?? tuning.controls.pedals.defaultSizeScale
    }

    // MARK: Touch input (called by the controls view)

    public func drag(_ points: Double) { processor.drag(offsetPoints: points) }
    public func endDrag() { processor.endDrag() }
    public func gas(_ held: Bool) { processor.setGas(held) }
    public func brake(_ held: Bool) { processor.setBrake(held) }
    /// Moves the steering hold one step (VoiceOver adjustable: increment = right, decrement = left).
    public func stepAccessibilitySteer(by delta: Int) {
        setAccessibilitySteer(accessibilitySteer + delta)
    }
    public func setAccessibilitySteer(_ value: Int) {
        let clamped = min(max(value, -1), 1)
        if clamped != accessibilitySteer { accessibilitySteer = clamped }
        if accessibilitySteer == 0 { processor.endDrag() }
        else { processor.drag(offsetPoints: Double(accessibilitySteer) * processor.config.fullLockDragPoints) }
    }
    public func tapReset() { processor.tap(.reset) }

    /// Called every frame by the controls view: samples touches into the session and feeds the tutorial.
    public func frame(dt: Double) {
        guard !isPaused, result == nil else { return }
        let input = processor.frame(dt: dt)
        feel?.react(to: [], hud: hud)   // engine and wind follow speed every frame, not only on events
        lastInput = input
        session.input = input
        guard case .running = hud.phase, !storedTutorial.isFinished else { return }
        let h = hud
        var next = storedTutorial
        next.update(dt: dt, TutorialObservation(
            speedMps: Double(h.speedMph) * tuning.mphToMps, steerAbs: abs(input.steer), brake: input.brakeQ > 0,
            trafficAheadWithinMetres: h.nearestTrafficAheadMetres.map(Double.init),
            cameraDistanceMetres: h.camera?.distanceMetres,
            overTolerance: tuning.tolerance.isOver(speedMph: h.speedMph, limitMph: h.limitMph)))
        tutorial = next
        if tutorial.isFinished, !settings.tutorialCompleted { settings.markTutorialCompleted() }
    }

    // MARK: Actions

    public func pause() {
        guard result == nil else { return }
        if accessibilitySteer != 0 { accessibilitySteer = 0 }
        processor.releaseAll(); session.isPaused = true
        feel?.stopAll()
    }
    public func resume() { showSettings = false; session.isPaused = false }

    /// Restarts the same run (same van spot). Only the first-run tutorial uses this; a Time Trial attempt builds a
    /// new session with a fresh van seed instead. Returns false and shows the failure if the session could not restart.
    @discardableResult
    public func restartSameRun() -> Bool {
        accessibilitySteer = 0; processor.releaseAll(); showSettings = false
        feel?.stopAll()
        session.restart()
        if session.restartError != nil {
            restartFailed = true
            return false
        }
        restartFailed = false
        endApplied = false; summary = nil
        var t = TutorialController(tuning: tuning.tutorial)
        if settings.tutorialCompleted { t.skip() }
        tutorial = t
        return true
    }

    public func quit() {
        accessibilitySteer = 0; processor.releaseAll(); showSettings = false
        feel?.stopAll()
        session.quit()
    }

    /// The run screen is going away (menu, a new run, the app left the foreground for good).
    public func leave() { processor.releaseAll(); feel?.stopAll() }

    public func skipTutorial() { tutorial.skip(); settings.markTutorialCompleted() }

    // MARK: GameEventObserver

    public func handle(_ events: [GameEvent], hud: HUDSnapshot) {
        tutorial.handle(events)
        feel?.react(to: events, hud: hud)
        for e in events {
            if case .ended(let result) = e { runEnded(result) }
        }
    }

    /// The only place a result reaches the save. `.ended` arrives once per run; `endApplied` guards a repeat.
    private func runEnded(_ result: RunResult) {
        accessibilitySteer = 0; processor.releaseAll()
        guard !endApplied else { return }
        endApplied = true
        guard result.outcome != .quit else { return }
        if !settings.tutorialCompleted { tutorial.skip(); settings.markTutorialCompleted() }
        guard let core else { return }
        let (before, after) = settings.owner.apply(result, core: core)
        // Only a run the plausibility check turned down is "not counted"; an honest run that earns nothing is not.
        let rejected = RunPlausibility.rejects(result, rules: core.modeRules)
        func best(_ save: SaveGame) -> Double? {
            save.bests.first { $0.section == result.setup.sections.first && $0.mode == result.setup.mode && $0.ranked == result.setup.ranked }?
                .bestFinalSeconds
        }
        let improved = result.outcome == .finished && best(after) != nil && best(after) != best(before)
        summary = RunSummary(coinsGained: after.coins - before.coins, totalCoins: after.coins, bestSeconds: best(after),
                             isNewBest: improved, notCounted: rejected)
    }
}
