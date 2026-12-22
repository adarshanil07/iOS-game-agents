// Owner: platform-ui-engineer. Core Haptics and AVFoundation back ends for FeelPlayer.
import AVFoundation
import CoreHaptics
import Foundation
#if canImport(UIKit)
import UIKit
#endif

// MARK: Core Haptics

/// Does nothing on hardware without haptics (iPad, simulator, Mac).
@MainActor
public final class CoreHapticsOutput: FeelHapticOutput {
    private var engine: CHHapticEngine?
    /// Cached so each play does not call `start()` on a running engine. Cleared by the stopped and reset handlers.
    private(set) var engineRunning = false
    private let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    public init() {}

    public func play(intensity: Double, sharpness: Double, seconds: Double) {
        guard supported else { return }
        let params = [
            CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(min(max(intensity, 0), 1))),
            CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(min(max(sharpness, 0), 1))),
        ]
        let event = CHHapticEvent(eventType: .hapticContinuous, parameters: params, relativeTime: 0, duration: seconds)
        for attempt in 0..<2 {
            do {
                let engine = try ensureEngine()
                let player = try engine.makePlayer(with: CHHapticPattern(events: [event], parameters: []))
                if !engineRunning { try engine.start(); engineRunning = true }
                try player.start(atTime: CHHapticTimeImmediate)
                return
            } catch {
                discardEngine()   // rebuild once after a stopped or reset engine
                if attempt == 1 { return }
            }
        }
    }

    /// Called when the system stops the engine (audio interruption, idle shutdown, app switch).
    func handleStopped() { engineRunning = false }

    /// Called after a server-side reset: the engine object is still valid but must be started again.
    func handleReset() { engineRunning = false }

    private func discardEngine() {
        engine?.stop(); engine = nil; engineRunning = false
    }

    private func ensureEngine() throws -> CHHapticEngine {
        if let engine { return engine }
        let made = try CHHapticEngine()
        made.isAutoShutdownEnabled = true
        // Handlers run on an arbitrary queue; hop to the main actor. Weak: the engine holds these closures.
        made.stoppedHandler = { [weak self] _ in Task { @MainActor in self?.handleStopped() } }
        made.resetHandler = { [weak self] in Task { @MainActor in self?.handleReset() } }
        engine = made
        engineRunning = false
        return made
    }
}

// MARK: Placeholder sound synthesis

/// Placeholder cues until art-audio ships real sounds in WorldAssets (GameServices does not depend on it yet).
/// Simple sweeps and noise bursts; replaced file by file without touching FeelPlayer.
enum PlaceholderSynth {
    struct Spec { var startHz: Double; var endHz: Double; var seconds: Double; var noise: Double; var gain: Double }

    static let sampleRate = 44_100.0

    static func spec(for cue: FeelCue) -> Spec {
        switch cue {
        case .countdownTick: Spec(startHz: 660, endHz: 660, seconds: 0.12, noise: 0, gain: 0.4)
        case .go: Spec(startHz: 880, endHz: 1_320, seconds: 0.35, noise: 0.1, gain: 0.5)
        case .nearMiss: Spec(startHz: 300, endHz: 900, seconds: 0.25, noise: 0.5, gain: 0.35)
        case .chainUp: Spec(startHz: 784, endHz: 1_175, seconds: 0.2, noise: 0, gain: 0.35)
        case .chainBreak: Spec(startHz: 220, endHz: 110, seconds: 0.2, noise: 0.1, gain: 0.35)
        case .scrape: Spec(startHz: 180, endHz: 140, seconds: 0.3, noise: 0.9, gain: 0.4)
        case .crash: Spec(startHz: 200, endHz: 70, seconds: 0.4, noise: 0.4, gain: 0.6)
        case .wreck: Spec(startHz: 160, endHz: 50, seconds: 0.6, noise: 0.5, gain: 0.7)
        case .cameraWarning: Spec(startHz: 1_000, endHz: 1_000, seconds: 0.15, noise: 0, gain: 0.3)
        case .cameraFlash: Spec(startHz: 1_800, endHz: 600, seconds: 0.18, noise: 0.6, gain: 0.5)
        case .cameraPassLegal: Spec(startHz: 880, endHz: 1_760, seconds: 0.25, noise: 0, gain: 0.35)
        case .boostStart: Spec(startHz: 150, endHz: 600, seconds: 0.6, noise: 0.5, gain: 0.5)
        case .sirenFirstHeard: Spec(startHz: 700, endHz: 950, seconds: 0.5, noise: 0, gain: 0.3)
        case .heatUp: Spec(startHz: 500, endHz: 800, seconds: 0.3, noise: 0, gain: 0.4)
        case .lineOfSightLost: Spec(startHz: 600, endHz: 300, seconds: 0.3, noise: 0.1, gain: 0.3)
        case .escaped: Spec(startHz: 523, endHz: 1_046, seconds: 0.6, noise: 0, gain: 0.5)
        case .caughtMeterTick: Spec(startHz: 440, endHz: 440, seconds: 0.06, noise: 0, gain: 0.3)
        case .caught: Spec(startHz: 392, endHz: 523, seconds: 0.5, noise: 0, gain: 0.45)
        case .offenceCleanLicence: Spec(startHz: 1_200, endHz: 800, seconds: 0.5, noise: 0.1, gain: 0.45)
        case .finish: Spec(startHz: 392, endHz: 784, seconds: 0.8, noise: 0.2, gain: 0.55)
        case .medal: Spec(startHz: 1_320, endHz: 1_320, seconds: 0.35, noise: 0, gain: 0.45)
        case .uiTap: Spec(startHz: 900, endHz: 700, seconds: 0.04, noise: 0.1, gain: 0.3)
        }
    }

    /// Mono Float32 buffer: a frequency sweep mixed with noise, with a short attack and a linear fade-out.
    static func buffer(_ spec: Spec, loopable: Bool = false) -> AVAudioPCMBuffer? {
        guard let format = AVAudioFormat(commonFormat: .pcmFormatFloat32, sampleRate: sampleRate, channels: 1, interleaved: false) else { return nil }
        let frames = AVAudioFrameCount(max(spec.seconds * sampleRate, 1))
        guard let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frames), let data = buffer.floatChannelData?[0] else { return nil }
        buffer.frameLength = frames
        var phase = 0.0
        var seed: UInt32 = 0x9E37_79B9   // fixed seed: the same bytes every run
        let count = Int(frames)
        for i in 0..<count {
            let t = Double(i) / Double(count)
            phase += 2 * .pi * (spec.startHz + (spec.endHz - spec.startHz) * t) / sampleRate
            seed = seed &* 1_664_525 &+ 1_013_904_223
            let noise = Double(Int32(bitPattern: seed)) / Double(Int32.max)
            let tone = sin(phase)
            let envelope = loopable ? 1 : min(Double(i) / 220, 1) * (1 - t)
            data[i] = Float((tone * (1 - spec.noise) + noise * spec.noise) * spec.gain * envelope)
        }
        return buffer
    }
}

// MARK: Audio output

/// Activates the audio session. The live one does it on a background queue because `setActive(true)` can block
/// for a while and must never run on the main thread. Tests substitute a fake.
protocol FeelAudioSession: Sendable {
    /// Returns true when the session is active. Never throws; a failure means "stay silent".
    func activate() async -> Bool
}

struct LiveFeelAudioSession: FeelAudioSession {
    func activate() async -> Bool {
        #if os(iOS)
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            DispatchQueue.global(qos: .userInitiated).async {
                let session = AVAudioSession.sharedInstance()
                do {
                    try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
                    try session.setActive(true)
                    continuation.resume(returning: true)
                } catch {
                    continuation.resume(returning: false)
                }
            }
        }
        #else
        true
        #endif
    }
}

/// One player node per cue plus two looping layers (engine, wind). Uses the ambient session category, so the
/// silent switch mutes effects and other apps' audio keeps playing.
@MainActor
public final class SynthFeelAudio: FeelAudioOutput {
    /// Lazy: creating the engine and touching `mainMixerNode` talks to the audio server, which can time out and
    /// abort the process (T-131). Nothing reaches it until the session is active and a cue or run needs sound.
    private lazy var engine = AVAudioEngine()
    private let startEngine: @MainActor (AVAudioEngine) throws -> Void
    /// Failed engine starts. One retry is allowed on the next run; after that the game stays silent.
    private(set) var engineStartFailures = 0
    private var engineRetryArmed = false
    private var pendingEffectsVolume: Float = 1
    /// True once the engine failed to start and no retry is left. The game runs silently.
    public var isUnavailable: Bool { engineStartFailures >= 2 || (engineStartFailures == 1 && !engineRetryArmed) }
    private var oneShots: [FeelCue: (node: AVAudioPlayerNode, buffer: AVAudioPCMBuffer)] = [:]
    private let engineLoop = AVAudioPlayerNode()
    private let enginePitch = AVAudioUnitTimePitch()
    private let windLoop = AVAudioPlayerNode()
    private var engineLoopBuffer: AVAudioPCMBuffer?
    private var windLoopBuffer: AVAudioPCMBuffer?
    var loopsStarted = false
    private var loopsNeedRestart = false
    public var needsContinuousRefresh: Bool { loopsNeedRestart }
    private var prepared = false
    // Written only in init and deinit. Observation tokens are not Sendable, so deinit reads them through this
    // box, which is safe because nothing else touches them after init.
    private nonisolated(unsafe) var observers: [NSObjectProtocol] = []

    private let mix: FeelTuning.SynthMix
    private let session: any FeelAudioSession
    /// True once the session activated. The engine starts only when this is set.
    private(set) var sessionActive = false
    private var activationTask: Task<Void, Never>?
    private var activationFailed = false
    /// Bumped by stopAll, interruptions and each new activation, so a late result is dropped.
    private var activationGeneration = 0
    private(set) var engineStartAttempts = 0

    public convenience init(mix: FeelTuning.SynthMix) {
        self.init(mix: mix, session: LiveFeelAudioSession())
    }

    init(mix: FeelTuning.SynthMix, session: any FeelAudioSession,
         startEngine: @escaping @MainActor (AVAudioEngine) throws -> Void = { try $0.start() }) {
        self.mix = mix
        self.session = session
        self.startEngine = startEngine
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleEngineReset() }
        })
        #if os(iOS)
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { @MainActor in self?.handleInterruption(typeRaw: raw) }
        })
        #endif
    }

    deinit { for token in observers { NotificationCenter.default.removeObserver(token) } }

    /// Only starts the (off-main) session activation. The engine graph is built later, on first use.
    public func warmUp() {
        activationFailed = false   // an explicit warm-up may retry after an earlier failure
        beginActivationIfNeeded()
    }

    /// Starts one asynchronous activation unless one is pending, done, or failed. Never blocks the main thread.
    private func beginActivationIfNeeded() {
        guard !sessionActive, activationTask == nil, !activationFailed else { return }
        activationGeneration += 1
        let generation = activationGeneration
        let session = session
        activationTask = Task { [weak self] in
            let ok = await session.activate()
            self?.activationFinished(ok: ok, generation: generation)
        }
    }

    private func activationFinished(ok: Bool, generation: Int) {
        guard generation == activationGeneration else { return }   // stopAll or an interruption won
        activationTask = nil
        sessionActive = ok
        activationFailed = !ok
    }

    /// Drops any pending or finished activation so nothing starts until the next explicit request.
    private func invalidateSession() {
        activationGeneration += 1
        activationTask?.cancel()
        activationTask = nil
        sessionActive = false
    }

    private func prepare() {
        guard !prepared else { return }
        prepared = true
        for cue in FeelCue.allCases {
            guard let buffer = PlaceholderSynth.buffer(PlaceholderSynth.spec(for: cue)) else { continue }
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
            oneShots[cue] = (node, buffer)
        }
        engine.attach(engineLoop); engine.attach(enginePitch); engine.attach(windLoop)
        if let engineBuffer = PlaceholderSynth.buffer(.init(startHz: 90, endHz: 90, seconds: 0.5, noise: 0.15, gain: 0.25), loopable: true) {
            engine.connect(engineLoop, to: enginePitch, format: engineBuffer.format)
            engine.connect(enginePitch, to: engine.mainMixerNode, format: engineBuffer.format)
            engineLoopBuffer = engineBuffer
        }
        if let windBuffer = PlaceholderSynth.buffer(.init(startHz: 400, endHz: 400, seconds: 1, noise: 1, gain: 0.3), loopable: true) {
            engine.connect(windLoop, to: engine.mainMixerNode, format: windBuffer.format)
            windLoopBuffer = windBuffer
        }
        engine.mainMixerNode.outputVolume = pendingEffectsVolume
        scheduleLoops(afterReset: false)
    }

    /// (Re)queues the looping buffers. Players drop their queue when the engine stops, so this runs after resets too.
    private func scheduleLoops(afterReset: Bool = true) {
        engineLoop.stop(); windLoop.stop()
        if let buffer = engineLoopBuffer { engineLoop.scheduleBuffer(buffer, at: nil, options: .loops) }
        if let buffer = windLoopBuffer { windLoop.scheduleBuffer(buffer, at: nil, options: .loops) }
        engineLoop.volume = 0; windLoop.volume = 0
        loopsStarted = false
        loopsNeedRestart = afterReset
    }

    /// Engine configuration changed (route change, interruption end): the engine has stopped and the loop players
    /// are silent. Requeue them; the next `updateContinuous` starts them again.
    func handleEngineReset() {
        guard prepared else { return }
        scheduleLoops()
    }

    func handleInterruption(typeRaw: UInt?) {
        guard prepared else { return }
        #if os(iOS)
        if typeRaw == AVAudioSession.InterruptionType.began.rawValue {
            invalidateSession()
            scheduleLoops()
        } else if typeRaw == AVAudioSession.InterruptionType.ended.rawValue {
            invalidateSession()
            activationFailed = false
            beginActivationIfNeeded()
            scheduleLoops()
        }
        #endif
    }

    private func ensureRunning() -> Bool {
        beginActivationIfNeeded()
        guard sessionActive else { return false }   // not active yet (or failed): stay silent, game keeps playing
        guard !isUnavailable else { return false }
        prepare()
        if engine.isRunning { return true }
        engineStartAttempts += 1
        engineRetryArmed = false
        do { try startEngine(engine) } catch {
            engineStartFailures += 1
            return false
        }
        // The engine was down, so any loop that was "started" is not playing any more.
        if loopsStarted { scheduleLoops() }
        return true
    }

    public func play(_ cue: FeelCue) {
        guard ensureRunning(), let entry = oneShots[cue] else { return }
        entry.node.scheduleBuffer(entry.buffer, at: nil, options: .interrupts)
        if !entry.node.isPlaying { entry.node.play() }
    }

    public func updateContinuous(running: Bool, speedFraction: Double, highSpeed: Bool) {
        guard running else { silenceLoops(); return }
        guard ensureRunning() else { return }
        if !loopsStarted { engineLoop.play(); windLoop.play(); loopsStarted = true; loopsNeedRestart = false }
        // Engine pitch follows speed (cents), wind fades in at high speed. Placeholder mix values.
        // The mix comes from feel.json placeholderSynthMix.
        let e = mix.engine, w = mix.wind
        enginePitch.pitch = Float(speedFraction * e.pitchRangeCents)
        engineLoop.volume = Float(e.volumeAtRest + e.volumeGainAtFullSpeed * speedFraction)
        windLoop.volume = (highSpeed || !w.onlyAtHighSpeed) ? Float(w.volumeAtRest + w.volumeGainAtFullSpeed * speedFraction) : 0
    }

    public func setEffectsVolume(_ volume: Double) {
        pendingEffectsVolume = Float(min(max(volume, 0), 1))
        if prepared { engine.mainMixerNode.outputVolume = pendingEffectsVolume }
    }

    public func stopAll() {
        // A pending activation is dropped so it cannot start sound later; a finished one is kept so the next
        // run's first cue is not lost. A failed one may retry once, on the next request.
        if activationTask != nil { invalidateSession() }
        activationFailed = false
        if engineStartFailures == 1 { engineRetryArmed = true }   // the next run retries the engine once
        silenceLoops()
        for (_, entry) in oneShots { entry.node.stop() }
    }

    private func silenceLoops() {
        guard loopsStarted else { return }
        engineLoop.volume = 0; windLoop.volume = 0
    }
}

// MARK: Live factory

extension FeelPlayer {
    /// The shipping wiring: Core Haptics, synthesized placeholder audio, system Reduce Motion.
    public static func live(tuning: FeelTuning, mphPerMps: Double) -> FeelPlayer {
        #if canImport(UIKit)
        let system: @MainActor () -> Bool = { UIAccessibility.isReduceMotionEnabled }
        #else
        let system: @MainActor () -> Bool = { false }
        #endif
        return FeelPlayer(tuning: tuning, mphPerMps: mphPerMps, haptics: CoreHapticsOutput(), audio: SynthFeelAudio(mix: tuning.placeholderSynthMix),
                          systemReduceMotion: system)
    }
}
