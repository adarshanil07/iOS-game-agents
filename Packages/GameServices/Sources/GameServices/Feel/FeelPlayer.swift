// Owner: platform-ui-engineer. GDD section 8. Never changes game state.
import CoreContracts
import Foundation

@MainActor
public protocol FeelHapticOutput: AnyObject {
    func play(intensity: Double, sharpness: Double, seconds: Double)
}

@MainActor
public protocol FeelAudioOutput: AnyObject {
    func play(_ cue: FeelCue)
    /// Continuous layers: engine pitch follows speed, wind rush at high speed. `running` false silences both.
    func updateContinuous(running: Bool, speedFraction: Double, highSpeed: Bool)
    func setEffectsVolume(_ volume: Double)
    func stopAll()
}

@MainActor
public final class FeelPlayer: FeelPlaying {
    private let tuning: FeelTuning
    private let mphPerMps: Double
    private let haptics: any FeelHapticOutput
    private let audio: any FeelAudioOutput
    private let systemReduceMotion: @MainActor () -> Bool
    private var hapticsEnabled = true
    private var inGameReduceMotion = false

    /// Receives the Reduce-Motion-adjusted visual side of every cue (camera shake, FOV, flash, slow-mo, popup).
    public var onVisualEffect: (@MainActor (FeelVisualEffect) -> Void)?

    public init(tuning: FeelTuning, mphPerMps: Double, haptics: any FeelHapticOutput, audio: any FeelAudioOutput,
                systemReduceMotion: @escaping @MainActor () -> Bool) {
        self.tuning = tuning; self.mphPerMps = mphPerMps; self.haptics = haptics; self.audio = audio
        self.systemReduceMotion = systemReduceMotion
    }

    public var reduceMotion: Bool { inGameReduceMotion || systemReduceMotion() }

    public func setHapticsEnabled(_ enabled: Bool) { hapticsEnabled = enabled }
    public func setReduceMotion(_ enabled: Bool) { inGameReduceMotion = enabled }
    public func setEffectsVolume(_ volume: Double) { audio.setEffectsVolume(volume) }
    public func stopAll() { audio.stopAll() }

    /// Speed layers for the world view (speed lines, motion blur, FOV widening) at the given speed.
    public func speedState(speedMps: Double) -> FeelSpeedState {
        FeelPlanner.speedState(speedMps: speedMps, tuning: tuning, reduceMotion: reduceMotion)
    }

    public func react(to events: [GameEvent], hud: HUDSnapshot) {
        var running = false
        if case .running = hud.phase { running = true }
        react(events: events, speedMps: mphPerMps > 0 ? Double(hud.speedMph) / mphPerMps : 0, running: running)
    }

    func react(events: [GameEvent], speedMps: Double, running: Bool) {
        let cues = FeelPlanner.cues(for: events)
        let reduce = reduceMotion
        for cue in cues {
            audio.play(cue)
            if let effect = FeelPlanner.visual(for: cue, tuning: tuning, reduceMotion: reduce) { onVisualEffect?(effect) }
        }
        if hapticsEnabled, let h = FeelPlanner.strongestHaptic(of: cues, tuning: tuning) {
            haptics.play(intensity: h.level.intensity, sharpness: h.level.sharpness, seconds: h.seconds)
        }
        let span = max(tuning.speedEffects.maxMotionBlurAtMps, .leastNonzeroMagnitude)
        audio.updateContinuous(running: running, speedFraction: min(max(speedMps / span, 0), 1),
                               highSpeed: speedMps >= tuning.speedEffects.speedLinesFromMps)
    }
}
