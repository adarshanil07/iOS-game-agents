// Owner: platform-ui-engineer. Connects a `RunSessionDriving` to the touch controls, tutorial and screens.
import CoreContracts
import GameWorld
import Observation
import SwiftUI

@MainActor @Observable
public final class RunViewModel: GameEventObserver {
    public let session: any RunSessionDriving
    public let tuning: UITuning
    public let settings: SettingsModel
    public private(set) var processor: InputProcessor
    public private(set) var tutorial: TutorialController
    public var showSettings = false
    /// Shown for a moment after the countdown reaches zero.
    public private(set) var goVisibleUntilDriven: Double = 0.8

    private var lastInput: PlayerInput = .neutral
    /// VoiceOver / Switch Control steering: -1 left, 0 centre, 1 right. Held until changed or released.
    public private(set) var accessibilitySteer = 0

    public init(session: any RunSessionDriving, tuning: UITuning, settings: SettingsModel, tutorialEnabled: Bool) {
        self.session = session; self.tuning = tuning; self.settings = settings
        processor = InputProcessor(config: .init(tuning.controls, autoThrottle: tuning.controls.autoThrottle.defaultOn))
        var t = TutorialController(tuning: tuning.tutorial)
        if !tutorialEnabled { t.skip() }
        tutorial = t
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
        accessibilitySteer = min(max(value, -1), 1)
        if accessibilitySteer == 0 { processor.endDrag() }
        else { processor.drag(offsetPoints: Double(accessibilitySteer) * processor.config.fullLockDragPoints) }
    }
    public func tapReset() { processor.tap(.reset) }

    /// Called every frame by the controls view: samples touches into the session and feeds the tutorial.
    public func frame(dt: Double) {
        guard !isPaused, result == nil else { return }
        let input = processor.frame(dt: dt)
        lastInput = input
        session.input = input
        guard case .running = hud.phase else { return }
        let h = hud
        tutorial.update(dt: dt, TutorialObservation(
            speedMps: Double(h.speedMph) * tuning.mphToMps, steerAbs: abs(input.steer), brake: input.brakeQ > 0,
            // Contract gap: HUDSnapshot has no "traffic ahead" distance, so step 3 is shown straight after step 2.
            trafficAheadWithinMetres: 0,
            cameraDistanceMetres: h.camera?.distanceMetres,
            overTolerance: tuning.tolerance.isOver(speedMph: h.speedMph, limitMph: h.limitMph)))
        if tutorial.isFinished, !settings.tutorialCompleted { settings.markTutorialCompleted() }
    }

    // MARK: Actions

    public func pause() { guard result == nil else { return }; accessibilitySteer = 0; processor.releaseAll(); session.isPaused = true }
    public func resume() { showSettings = false; session.isPaused = false }
    public func restart() { accessibilitySteer = 0; processor.releaseAll(); showSettings = false; session.restart() }
    public func quit() { accessibilitySteer = 0; processor.releaseAll(); showSettings = false; session.quit() }
    public func skipTutorial() { tutorial.skip(); settings.markTutorialCompleted() }

    // MARK: GameEventObserver

    public func handle(_ events: [GameEvent], hud: HUDSnapshot) {
        tutorial.handle(events)
        for e in events {
            if case .ended = e { accessibilitySteer = 0; processor.releaseAll() }
        }
    }
}
