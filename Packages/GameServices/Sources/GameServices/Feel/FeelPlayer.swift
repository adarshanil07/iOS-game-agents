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
    /// Builds sounds ahead of first use so the first cue (the countdown) does not hitch. Safe to call repeatedly.
    func warmUp()
    /// Continuous layers: engine pitch follows speed, wind rush at high speed. `running` false silences both.
    func updateContinuous(running: Bool, speedFraction: Double, highSpeed: Bool)
    func setEffectsVolume(_ volume: Double)
    func stopAll()
    /// Rear tyre slip 0...1 for the skid layer. Optional: outputs without a skid layer ignore it.
    func setRearSlip(_ slip: Double)
    /// Engine speed 0...1 of redline from the gearbox, so engine bands follow gear changes. Nil = derive from speed.
    func setEngineRpmFraction(_ fraction: Double?)
    /// True after the output dropped its loops (route change, interruption): the next update must be sent even at a steady speed.
    var needsContinuousRefresh: Bool { get }
}

extension FeelAudioOutput {
    public func warmUp() {}
    public func setRearSlip(_ slip: Double) {}
    public func setEngineRpmFraction(_ fraction: Double?) {}
    public var needsContinuousRefresh: Bool { false }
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
    private var lastHeat = 0
    private struct ContinuousKey: Equatable { var running: Bool; var step: Int; var high: Bool; var rpmStep: Int }
    private var lastContinuous: ContinuousKey?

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
    public func stopAll() { audio.stopAll(); lastContinuous = nil; lastHeat = 0 }

    /// Rear slip 0...1 from the world; drives the tyre skid layer on the next continuous update.
    public func setRearSlip(_ slip: Double) { audio.setRearSlip(slip) }

    /// Call once at load (before the first countdown) so audio is built off the gameplay path.
    public func warmUp() { audio.warmUp() }

    /// Speed layers for the world view (speed lines, motion blur, FOV widening) at the given speed.
    public func speedState(speedMps: Double) -> FeelSpeedState {
        FeelPlanner.speedState(speedMps: speedMps, tuning: tuning, reduceMotion: reduceMotion)
    }

    public func react(to events: [GameEvent], hud: HUDSnapshot) {
        var running = false
        if case .running = hud.phase { running = true }
        // HUDSnapshot carries no rear slip (contract), so an active drift stands in until it does (reported to the architect).
        let slip = hud.driftScore != nil ? Self.driftSlipStandIn : 0
        // gear 0 = no dynamics state; rpmFraction 0 = no redline: both fall back to speed.
        let rpm: Double? = hud.gear != 0 && hud.rpmFraction > 0 ? hud.rpmFraction : nil
        react(events: events, speedMps: mphPerMps > 0 ? Double(hud.speedMph) / mphPerMps : 0, running: running,
              rearSlip: slip, rpmFraction: rpm)
    }

    static let driftSlipStandIn = 0.7

    func react(events: [GameEvent], speedMps: Double, running: Bool, rearSlip: Double? = nil, rpmFraction: Double? = nil) {
        let cues = FeelPlanner.cues(for: events, lastHeat: &lastHeat)
        // Reduce Motion may call into UIAccessibility; only ask when a cue needs it.
        let reduce = cues.isEmpty ? false : reduceMotion
        for cue in cues {
            audio.play(cue)
            if let effect = FeelPlanner.visual(for: cue, tuning: tuning, reduceMotion: reduce) { onVisualEffect?(effect) }
        }
        if hapticsEnabled, let h = FeelPlanner.strongestHaptic(of: cues, tuning: tuning) {
            haptics.play(intensity: h.level.intensity, sharpness: h.level.sharpness, seconds: h.seconds)
        }
        let span = max(tuning.speedEffects.maxMotionBlurAtMps, .leastNonzeroMagnitude)
        let fraction = min(max(speedMps / span, 0), 1)
        let high = speedMps >= tuning.speedEffects.speedLinesFromMps
        // Skip the audio call when nothing audible changed (1/64 steps of speed).
        if let rearSlip { audio.setRearSlip(min(max(rearSlip, 0), 1)) }
        audio.setEngineRpmFraction(rpmFraction.map { min(max($0, 0), 1) })
        let key = ContinuousKey(running: running, step: Int((fraction * 64).rounded()), high: high,
                                rpmStep: Int(((rpmFraction ?? -1) * 64).rounded()))
        guard key != lastContinuous || audio.needsContinuousRefresh else { return }
        lastContinuous = key
        audio.updateContinuous(running: running, speedFraction: fraction, highSpeed: high)
    }
}
