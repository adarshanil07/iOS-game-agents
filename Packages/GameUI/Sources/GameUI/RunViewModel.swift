// Owner: platform-ui-engineer. Connects a `RunSessionDriving` to the touch controls, tutorial and screens.
import CoreContracts
import GameCore
import GameServices
import GameWorld
import Observation
import SwiftUI
import UIKit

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

/// A drift end with a serial number so repeats are distinguishable.
public struct DriftEndNotice: Equatable, Sendable {
    public var serial: Int
    public var end: GameEvent.DriftEnd
    /// When the event arrived. A pill rebuilt later (pause, settings) must not replay an old flash.
    public var at: ContinuousClock.Instant = .now
    /// How long the pill shows the flash.
    public static let flashSeconds = 1.2
    public func isFresh(now: ContinuousClock.Instant = .now) -> Bool {
        now - at < .seconds(Self.flashSeconds)
    }
}

/// Speech for VoiceOver. Queued behind whatever is being said, so two lines in one frame (a drift end and
/// "Finished") are both heard instead of the second cutting off the first.
enum QueuedSpeech {
    static func attributed(_ text: String) -> NSAttributedString {
        NSAttributedString(string: text, attributes: [.accessibilitySpeechQueueAnnouncement: true])
    }
    @MainActor static func post(_ text: String) {
        UIAccessibility.post(notification: .announcement, argument: attributed(text))
    }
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

    /// The HUD message slot: near miss, crash, wreck or ticket. Changes only on an event or when it expires.
    public private(set) var message: FeedbackMessage?
    /// True from the moment a finished run is saved until the chequered banner has been shown (or tapped away).
    /// The result is already applied to the save by then, so leaving the app during the banner loses nothing.
    public private(set) var showsFinishBanner = false
    @ObservationIgnored private var messageRemaining = 0.0
    @ObservationIgnored private var messageSerial = 0
    /// The most recent drift end, forwarded from `GameEvent.driftEnded`. The serial rises on every event so two
    /// identical drift ends in a row still change the value and fire the pill's flash.
    public private(set) var lastDriftEnd: DriftEndNotice?
    @ObservationIgnored private var driftEndSerial = 0
    var holdsOverlays: Bool { holdMessages }
    /// Screenshots only: keep the message on screen. Read once at creation, not every frame.
    #if DEBUG
    @ObservationIgnored private let holdMessages = DebugLaunch.flag("-uiHoldMessage")
    #else
    @ObservationIgnored private let holdMessages = false
    #endif
    @ObservationIgnored private var lastPenaltySeconds = 0.0
    /// Speaks a line to VoiceOver. Replaced in tests.
    @ObservationIgnored var announce: (String) -> Void = { QueuedSpeech.post($0) }

    /// True when this run started as the first-launch run with the tutorial.
    public let firstRun: Bool
    private let core: CoreTuning?
    private let feel: (any FeelPlaying)?
    private var endApplied = false
    @ObservationIgnored private var lastInput: PlayerInput = .neutral
    /// VoiceOver / Switch Control steering: -1 left, 0 centre, 1 right. Held until changed or released.
    public private(set) var accessibilitySteer = 0

    /// Rendering inputs QualityApplier needs besides the setting. Read-only to views, so unobserved.
    @ObservationIgnored public var deviceTier: RenderQuality.Tier
    @ObservationIgnored public private(set) var thermalDowngrade = false
    @ObservationIgnored public private(set) var systemReduceMotion = false
    @ObservationIgnored public private(set) var appliedQuality: RenderQuality?
    /// Replaced in tests.
    @ObservationIgnored var thermalState: () -> ProcessInfo.ThermalState = { ProcessInfo.processInfo.thermalState }
    @ObservationIgnored private var thermalPollRemaining = 0.0
    private static let thermalPollSeconds = 1.0

    /// `core` is needed to apply results to the save; without it (previews, input tests) a run changes nothing.
    public init(session: any RunSessionDriving, tuning: UITuning, settings: SettingsModel, tutorialEnabled: Bool,
                core: CoreTuning? = nil, feel: (any FeelPlaying)? = nil, firstRun: Bool = false,
                deviceTier: RenderQuality.Tier = QualityApplier.detectDeviceTier()) {
        self.firstRun = firstRun; self.deviceTier = deviceTier
        self.session = session; self.tuning = tuning; self.settings = settings; self.core = core; self.feel = feel
        processor = InputProcessor(config: .init(tuning.controls, autoThrottle: tuning.controls.autoThrottle.defaultOn,
                                                 sensitivity: settings.values.steeringPreset.sensitivity))
        var t = TutorialController(tuning: tuning.tutorial)
        if !tutorialEnabled { t.skip() }
        storedTutorial = t
        lastPenaltySeconds = session.hud.penaltySeconds
        session.addObserver(self)
        refreshQuality()   // run start
    }

    // MARK: Graphics quality (rendering only; the simulation never sees it)

    /// Resolves the saved setting, thermal tier and Reduce Motion into a `RenderQuality` and hands it to the session
    /// when it differs from what the session already has. Call at run start and when any of the three changes.
    public func refreshQuality() {
        let q = QualityApplier.quality(for: settings.values, deviceTier: deviceTier, thermalDowngrade: thermalDowngrade,
                                       systemReduceMotion: systemReduceMotion)
        guard q != appliedQuality else { return }
        appliedQuality = q
        session.setQuality(q)
    }

    /// The system Reduce Motion switch changed (the view reads it from the environment).
    public func setSystemReduceMotion(_ on: Bool) {
        guard on != systemReduceMotion else { return }
        systemReduceMotion = on
        refreshQuality()
    }

    /// Serious or critical heat lowers the tier; it returns only at nominal, so it does not flicker around fair.
    public func updateThermal(_ state: ProcessInfo.ThermalState) {
        let next: Bool
        switch state {
        case .serious, .critical: next = true
        case .nominal: next = false
        default: next = thermalDowngrade
        }
        guard next != thermalDowngrade else { return }
        thermalDowngrade = next
        refreshQuality()
    }

    /// Reads settings that affect input (sensitivity). Called when the settings sheet closes.
    private func applySteeringSettings() {
        processor.setSensitivity(settings.values.steeringPreset.sensitivity)
    }

    // MARK: Derived screen state

    public var hud: HUDSnapshot { session.hud }
    public var result: RunResult? { session.result }
    /// The results card shows once the run is over and, for a finish, the chequered banner has gone.
    public var showsResults: Bool { (result?.outcome).map { $0 != .quit } == true && !showsFinishBanner }
    /// Tutorial text for the banner. The camera step only says to slow down when the car is over the limit.
    public var tutorialPrompt: String? {
        guard let step = tutorial.activeStep else { return nil }
        if step.id == "camera", !isOverLimit { return HUDFormatting.tutorialCameraNeutral }
        return step.prompt
    }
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
        var want = settings.values.controlScale
        #if DEBUG
        if let v = DebugLaunch.value("-uiControlScale").flatMap(Double.init) { want = v }   // screenshots only
        #endif
        return options.min { abs($0 - want) < abs($1 - want) } ?? tuning.controls.pedals.defaultSizeScale
    }

    // MARK: Touch input (called by the controls view)

    /// The scheme the controls actually use: the saved one when it works, otherwise drag steering.
    public var steeringScheme: String {
        #if DEBUG
        if let v = DebugLaunch.value("-uiSteering") { return v }   // screenshots only
        #endif
        return SteeringOptions.effectiveScheme(settings.values.steeringPreset.scheme)
    }
    public var usesSteerButtons: Bool { steeringScheme == "buttonSteer" }
    private var leftHeld = false
    private var rightHeld = false
    /// A steering button (-1 left, 1 right) was pressed or let go. Both held cancels out; letting one go
    /// leaves the other's direction in force.
    public func steerButton(_ side: Int, held: Bool) {
        if side < 0 { leftHeld = held } else { rightHeld = held }
        processor.setSteerButton((rightHeld ? 1 : 0) - (leftHeld ? 1 : 0))
    }
    private func releaseInput() {
        leftHeld = false; rightHeld = false
        processor.releaseAll()
    }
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
        if message != nil, !holdMessages {
            messageRemaining -= dt.isFinite ? max(dt, 0) : 0
            if messageRemaining <= 0 { message = nil }
        }
        thermalPollRemaining -= dt.isFinite ? max(dt, 0) : 0
        if thermalPollRemaining <= 0 { thermalPollRemaining = Self.thermalPollSeconds; updateThermal(thermalState()) }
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
        releaseInput(); session.isPaused = true
        feel?.stopAll()
        lastDriftEnd = nil   // the HUD is rebuilt around a pause; an old flash must not replay
    }

    /// The pill calls this when its flash has run its course.
    public func driftFlashFinished(serial: Int) { if lastDriftEnd?.serial == serial { lastDriftEnd = nil } }
    public func resume() {
        showSettings = false
        applySteeringSettings(); refreshQuality()
        session.isPaused = false
    }

    /// Restarts the same run (same van spot). Only the first-run tutorial uses this; a Time Trial attempt builds a
    /// new session with a fresh van seed instead. Returns false and shows the failure if the session could not restart.
    @discardableResult
    public func restartSameRun() -> Bool {
        accessibilitySteer = 0; releaseInput(); showSettings = false
        feel?.stopAll()
        session.restart()
        if session.restartError != nil {
            restartFailed = true
            return false
        }
        restartFailed = false
        endApplied = false; summary = nil
        message = nil; showsFinishBanner = false; lastPenaltySeconds = hud.penaltySeconds
        lastDriftEnd = nil
        var t = TutorialController(tuning: tuning.tutorial)
        if settings.tutorialCompleted { t.skip() }
        tutorial = t
        return true
    }

    public func quit() {
        accessibilitySteer = 0; releaseInput(); showSettings = false
        feel?.stopAll()
        session.quit()
    }

    /// The run screen is going away (menu, a new run, the app left the foreground for good).
    public func leave() { releaseInput(); feel?.stopAll() }

    public func skipTutorial() { tutorial.skip(); settings.markTutorialCompleted() }

    // MARK: GameEventObserver

    public func handle(_ events: [GameEvent], hud: HUDSnapshot) {
        tutorial.handle(events)
        feel?.react(to: events, hud: hud)
        showMessage(for: events, hud: hud)
        for e in events {
            if case .driftEnded(let end) = e { driftEnded(end) }
        }
        for e in events {
            if case .ended(let result) = e { runEnded(result) }
        }
    }

    private func driftEnded(_ end: GameEvent.DriftEnd) {
        driftEndSerial += 1
        lastDriftEnd = DriftEndNotice(serial: driftEndSerial, end: end)
        announce(HUDFormatting.driftEndAccessibility(end.outcome, points: end.score.points))
    }

    /// Picks the message for this batch of events and puts it in the slot if it may replace what shows now.
    private func showMessage(for events: [GameEvent], hud: HUDSnapshot) {
        let delta = hud.penaltySeconds - lastPenaltySeconds
        lastPenaltySeconds = hud.penaltySeconds
        guard result == nil else { return }
        // Every penalty is spoken, even one that does not get the slot because a more important message shows.
        for c in Feedback.candidates(events: events, penaltyDelta: delta) where c.kind.isPenalty {
            announce(Feedback.spoken(FeedbackMessage(kind: c.kind, text: c.text, seconds: 0, serial: 0)))
        }
        guard let new = Feedback.choose(events: events, penaltyDelta: delta, popups: tuning.feel, serial: messageSerial + 1),
              Feedback.replaces(new, message) else { return }
        messageSerial += 1
        message = new
        messageRemaining = new.seconds
    }

    /// Ends the chequered banner early or on time (the view's timer calls it). Safe to call twice.
    public func endFinishBanner() { if showsFinishBanner { showsFinishBanner = false } }

    /// The only place a result reaches the save. `.ended` arrives once per run; `endApplied` guards a repeat.
    private func runEnded(_ result: RunResult) {
        accessibilitySteer = 0; releaseInput()
        guard !endApplied else { return }
        endApplied = true
        message = nil
        guard result.outcome != .quit else { return }
        if !settings.tutorialCompleted { tutorial.skip(); settings.markTutorialCompleted() }
        defer {
            // After the save below, never before: the banner is only decoration over an already stored result.
            if result.outcome == .finished {
                showsFinishBanner = true
                announce("Finished. Time \(HUDFormatting.resultTime(result.finalSeconds))")
            }
        }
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
