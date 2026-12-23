// Owner: platform-ui-engineer. Core Haptics and AVFoundation back ends for FeelPlayer.
import AudioToolbox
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
    /// Longest the session activation plus output probe may take before the game stays silent (T-144).
    static let timeoutSeconds = 8.0

    func activate() async -> Bool {
        #if os(iOS)
        await FeelTimedWork.run(timeout: Self.timeoutSeconds) {
            let session = AVAudioSession.sharedInstance()
            do {
                try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
                try session.setActive(true)
            } catch { return false }
            return FeelOutputProbe.run()
        }
        #else
        true
        #endif
    }
}

/// Runs blocking work on a background queue and gives up after a timeout. A late result is ignored and the
/// blocked thread is left to finish on its own, so the caller never waits on a stalled audio server.
enum FeelTimedWork {
    private final class Once: @unchecked Sendable {   // guards a single resume; all access is under the lock
        private let lock = NSLock()
        private var done = false
        func take() -> Bool { lock.lock(); defer { lock.unlock() }; if done { return false }; done = true; return true }
    }

    static func run(timeout: Double, work: @escaping @Sendable () -> Bool) async -> Bool {
        await withCheckedContinuation { (continuation: CheckedContinuation<Bool, Never>) in
            let once = Once()
            DispatchQueue.global(qos: .userInitiated).async {
                let ok = work()
                if once.take() { continuation.resume(returning: ok) }
            }
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + timeout) {
                if once.take() { continuation.resume(returning: false) }
            }
        }
    }
}

/// Checks that the audio server answers before an AVAudioEngine is created. When the server is stalled,
/// AVAudioEngine's first output-node call blocks and then aborts the whole process inside AudioToolbox
/// (`_ReportRPCTimeout`), which cannot be caught. AudioQueueStart on the same server fails with an error instead
/// of aborting, so a short silent queue is the probe. At most one probe runs at a time.
enum FeelOutputProbe {
    private static let inFlight = NSLock()   // held for the whole probe; tryLock failing means one is still blocked

    static func run() -> Bool {
        #if os(iOS)
        guard inFlight.`try`() else { return false }   // a previous probe is still stuck: the server is still stalled
        defer { inFlight.unlock() }
        var format = AudioStreamBasicDescription(
            mSampleRate: 44_100, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: 1, mBitsPerChannel: 32, mReserved: 0)
        var queue: AudioQueueRef?
        guard AudioQueueNewOutput(&format, { _, _, _ in }, nil, nil, nil, 0, &queue) == noErr, let queue else { return false }
        let started = AudioQueueStart(queue, nil) == noErr
        AudioQueueDispose(queue, true)
        return started
        #else
        return true
        #endif
    }
}

/// Loop parameters, already computed on the main actor so the host needs no tuning types.
struct FeelLoopParams: Sendable {
    var pitchCents: Float
    var engineVolume: Float
    var windVolume: Float
    /// Clip mix (T-140b), used only when the clips loaded. Per-band gains and playback rates, skid and traffic gains.
    var bandGains: [Float] = []
    var bandRates: [Float] = []
    var clipWindGain: Float = 0
    var skidGain: Float = 0
    var trafficGain: Float = 0
}

/// Owns every AVAudio object (engine, graph, mixer, players). Creating the engine, touching `mainMixerNode` and
/// `start()` talk to the audio server and can block for seconds or abort on an RPC timeout (T-131), so they run
/// only on this serial queue, never on the main actor. The main actor sends Sendable commands.
// @unchecked Sendable: all mutable state below is read and written only inside `queue.async` blocks (serial),
// and no AVAudio object ever leaves this class.
final class FeelEngineHost: @unchecked Sendable {
    private let queue = DispatchQueue(label: "game.feel.audio-engine", qos: .userInitiated)
    /// Tests inject this to replace the real engine entirely: no AVAudioEngine, graph or audio unit is created.
    private let fakeStart: (@Sendable () throws -> Void)?
    private var fakeRunning = false
    private var engine: AVAudioEngine?
    private var oneShots: [FeelCue: (node: AVAudioPlayerNode, buffer: AVAudioPCMBuffer)] = [:]
    // Lazy so none of these (a time-pitch unit instantiates an audio unit) is created before the first start.
    private var engineLoop = AVAudioPlayerNode()
    private var enginePitch = AVAudioUnitTimePitch()
    private var windLoop = AVAudioPlayerNode()
    private var clipLibrary: FeelClipLibrary?
    private var bandNodes: [(node: AVAudioPlayerNode, rate: AVAudioUnitVarispeed, buffer: AVAudioPCMBuffer)] = []
    private var extraLoops: [(node: AVAudioPlayerNode, buffer: AVAudioPCMBuffer)] = []   // skid, traffic bed
    private var engineLoopBuffer: AVAudioPCMBuffer?
    private var windLoopBuffer: AVAudioPCMBuffer?
    private var prepared = false
    private var loopsPlaying = false
    private var volume: Float = 1

    init(fakeStart: (@Sendable () throws -> Void)? = nil) { self.fakeStart = fakeStart }

    /// Builds the graph if needed and starts the engine. `completion` runs on the queue with the outcome.
    func start(volume: Float, completion: @escaping @Sendable (Bool) -> Void) {
        queue.async { [self] in
            self.volume = volume
            if let fakeStart {
                if fakeRunning { completion(true); return }
                do { try fakeStart() } catch { completion(false); return }
                fakeRunning = true
                completion(true)
                return
            }
            let engine = self.engine ?? AVAudioEngine()
            self.engine = engine
            prepareGraph(engine)
            if engine.isRunning { completion(true); return }
            do { try engine.start() } catch { completion(false); return }
            if loopsPlaying { scheduleLoops() }   // the engine was down: loops that were "playing" are not any more
            completion(true)
        }
    }

    /// Drops the engine and every node after a media-services reset (they are dead). The next start rebuilds all.
    func reset() {
        queue.async { [self] in
            engine = nil; prepared = false; loopsPlaying = false
            oneShots = [:]; bandNodes = []; extraLoops = []
            engineLoop = AVAudioPlayerNode(); enginePitch = AVAudioUnitTimePitch(); windLoop = AVAudioPlayerNode()
            fakeRunning = false
        }
    }

    func play(_ cue: FeelCue) {
        queue.async { [self] in
            guard engine?.isRunning == true, let entry = oneShots[cue] else { return }   // play() on a stopped engine raises an NSException
            entry.node.scheduleBuffer(entry.buffer, at: nil, options: .interrupts)
            if !entry.node.isPlaying { entry.node.play() }
        }
    }

    func update(_ params: FeelLoopParams) {
        queue.async { [self] in
            guard prepared, engine?.isRunning == true else { return }   // play() on a stopped engine raises an NSException
            if !loopsPlaying { playLoops() }
            if bandNodes.isEmpty {
                enginePitch.pitch = params.pitchCents
                engineLoop.volume = params.engineVolume
                windLoop.volume = params.windVolume
            } else {
                for (i, band) in bandNodes.enumerated() where i < params.bandGains.count && i < params.bandRates.count {
                    band.node.volume = params.bandGains[i]
                    band.rate.rate = params.bandRates[i]
                }
                if windLoopBuffer != nil { windLoop.volume = params.clipWindGain }
            }
            if extraLoops.count == 2 { extraLoops[0].node.volume = params.skidGain; extraLoops[1].node.volume = params.trafficGain }
        }
    }

    func silenceLoops() {
        queue.async { [self] in
            guard loopsPlaying else { return }
            setAllLoopVolumes(0)
        }
    }

    func setVolume(_ value: Float) {
        queue.async { [self] in
            volume = value
            if prepared { engine?.mainMixerNode.outputVolume = value }
        }
    }

    func stopOneShots() {
        queue.async { [self] in
            for (_, entry) in oneShots { entry.node.stop() }
        }
    }

    /// Players drop their queue when the engine stops, so loops are requeued after resets and interruptions.
    func requeueLoops() {
        queue.async { [self] in
            guard prepared, engine?.isRunning == true else { return }   // play() on a stopped engine raises an NSException
            scheduleLoops()
        }
    }

    /// Suspends until every command sent before this call has run. Tests only.
    func flush() async {
        await withCheckedContinuation { (c: CheckedContinuation<Void, Never>) in queue.async { c.resume() } }
    }

    // Queue-confined below.

    private func prepareGraph(_ engine: AVAudioEngine) {
        guard !prepared else { return }
        prepared = true
        for cue in FeelCue.allCases {
            guard let buffer = PlaceholderSynth.buffer(PlaceholderSynth.spec(for: cue)) else { continue }
            let node = AVAudioPlayerNode()
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
            oneShots[cue] = (node, buffer)
        }
        let library = FeelClipLibrary.load(bandRpm: FeelClipLibrary.manifestBandRpm())
        clipLibrary = library
        engine.attach(windLoop)
        if library.usesClipEngine {
            for case let buffer? in library.engineBands {
                let node = AVAudioPlayerNode(), rate = AVAudioUnitVarispeed()
                engine.attach(node); engine.attach(rate)
                engine.connect(node, to: rate, format: buffer.format)
                engine.connect(rate, to: engine.mainMixerNode, format: buffer.format)
                bandNodes.append((node, rate, buffer))
            }
        } else if let engineBuffer = PlaceholderSynth.buffer(.init(startHz: 90, endHz: 90, seconds: 0.5, noise: 0.15, gain: 0.25), loopable: true) {
            engine.attach(engineLoop); engine.attach(enginePitch)
            engine.connect(engineLoop, to: enginePitch, format: engineBuffer.format)
            engine.connect(enginePitch, to: engine.mainMixerNode, format: engineBuffer.format)
            engineLoopBuffer = engineBuffer
        }
        if let windBuffer = library.wind ?? PlaceholderSynth.buffer(.init(startHz: 400, endHz: 400, seconds: 1, noise: 1, gain: 0.3), loopable: true) {
            engine.connect(windLoop, to: engine.mainMixerNode, format: windBuffer.format)
            windLoopBuffer = windBuffer
        }
        if let skid = library.skid, let bed = library.trafficBed {   // both or neither: update() indexes them as a pair
            for buffer in [skid, bed] {
                let node = AVAudioPlayerNode()
                engine.attach(node)
                engine.connect(node, to: engine.mainMixerNode, format: buffer.format)
                extraLoops.append((node, buffer))
            }
        }
        engine.mainMixerNode.outputVolume = volume
        scheduleLoops()
    }

    private func scheduleLoops() {
        if engineLoopBuffer != nil { engineLoop.stop() }   // detached in clip mode
        windLoop.stop()
        for band in bandNodes { band.node.stop() }
        for extra in extraLoops { extra.node.stop() }
        if let buffer = engineLoopBuffer { engineLoop.scheduleBuffer(buffer, at: nil, options: .loops) }
        if let buffer = windLoopBuffer { windLoop.scheduleBuffer(buffer, at: nil, options: .loops) }
        for band in bandNodes { band.node.scheduleBuffer(band.buffer, at: nil, options: .loops) }
        for extra in extraLoops { extra.node.scheduleBuffer(extra.buffer, at: nil, options: .loops) }
        setAllLoopVolumes(0)
        loopsPlaying = false
    }

    private func playLoops() {
        if engineLoopBuffer != nil { engineLoop.play() }
        windLoop.play()
        for band in bandNodes { band.node.play() }
        for extra in extraLoops { extra.node.play() }
        loopsPlaying = true
    }

    private func setAllLoopVolumes(_ value: Float) {
        if engineLoopBuffer != nil { engineLoop.volume = value }
        windLoop.volume = value
        for band in bandNodes { band.node.volume = value }
        for extra in extraLoops { extra.node.volume = value }
    }
}

/// One player node per cue plus two looping layers (engine, wind). Uses the ambient session category, so the
/// silent switch mutes effects and other apps' audio keeps playing.
///
/// Main-actor side: a small state machine (session active, engine ready, failures) and Sendable commands to
/// `FeelEngineHost`. Cues sent before the engine is ready are dropped; continuous updates keep only the latest
/// value because each call recomputes from the caller's current speed.
@MainActor
public final class SynthFeelAudio: FeelAudioOutput {
    private let host: FeelEngineHost
    /// Failed engine starts. One retry is allowed on the next run; after that the game stays silent.
    private(set) var engineStartFailures = 0
    private var engineRetryArmed = false
    private var pendingEffectsVolume: Float = 1
    /// True once the engine failed to start and no retry is left. The game runs silently.
    public var isUnavailable: Bool { engineStartFailures >= 2 || (engineStartFailures == 1 && !engineRetryArmed) }
    /// Sendable ready flag: the host built the graph and the engine is running. Cues are dropped until it is set.
    private(set) var engineReady = false
    private var engineStarting = false
    /// Bumped on every reset or interruption so a start that finishes afterwards is not trusted.
    private var engineEpoch = 0
    var loopsStarted = false
    private var loopsNeedRestart = false
    public var needsContinuousRefresh: Bool { loopsNeedRestart }
    private var rearSlip = 0.0
    public func setRearSlip(_ slip: Double) { rearSlip = slip }
    private var engineRpmFraction: Double?
    public func setEngineRpmFraction(_ fraction: Double?) { engineRpmFraction = fraction }
    // Written only in init and deinit. Observation tokens are not Sendable, so deinit reads them through this
    // box, which is safe because nothing else touches them after init.
    private nonisolated(unsafe) var observers: [NSObjectProtocol] = []

    private let bandRpm = FeelClipMix.defaultBandRpm   // the host reads the manifest; these only shape gains, so defaults are close enough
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
         fakeStart: (@Sendable () throws -> Void)? = nil) {
        self.mix = mix
        self.session = session
        self.host = FeelEngineHost(fakeStart: fakeStart)
        let center = NotificationCenter.default
        observers.append(center.addObserver(forName: .AVAudioEngineConfigurationChange, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleEngineReset() }
        })
        #if os(iOS)
        observers.append(center.addObserver(forName: AVAudioSession.mediaServicesWereResetNotification, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.handleMediaServicesReset() }
        })
        observers.append(center.addObserver(forName: AVAudioSession.interruptionNotification, object: nil, queue: .main) { [weak self] note in
            let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt
            Task { @MainActor in self?.handleInterruption(typeRaw: raw) }
        })
        #endif
    }

    deinit { for token in observers { NotificationCenter.default.removeObserver(token) } }

    /// Only starts the (off-main) session activation. The engine graph is built later, off the main actor.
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
        engineReady = false
        engineEpoch += 1
    }

    private func engineStartFinished(ok: Bool, epoch: Int) {
        engineStarting = false
        guard epoch == engineEpoch else { return }   // a reset or interruption happened meanwhile: ask again
        if ok { engineReady = true } else { engineStartFailures += 1 }
    }

    /// Engine configuration changed (route change, interruption end): the engine has stopped and the loop players
    /// are silent. Requeue them; the next `updateContinuous` restarts the engine and the loops.
    func handleEngineReset() {
        engineReady = false
        engineEpoch += 1
        loopsStarted = false
        loopsNeedRestart = true
        host.requeueLoops()
    }

    /// The media server restarted: the engine and its nodes are invalid. Rebuild lazily once the session is active.
    func handleMediaServicesReset() {
        invalidateSession()
        activationFailed = false
        engineStartFailures = 0
        engineRetryArmed = false
        engineStarting = false
        loopsStarted = false
        loopsNeedRestart = true
        host.reset()
        beginActivationIfNeeded()
    }

    func handleInterruption(typeRaw: UInt?) {
        #if os(iOS)
        if typeRaw == AVAudioSession.InterruptionType.began.rawValue {
            invalidateSession()
            requeueLoops()
        } else if typeRaw == AVAudioSession.InterruptionType.ended.rawValue {
            invalidateSession()
            activationFailed = false
            beginActivationIfNeeded()
            requeueLoops()
        }
        #endif
    }

    private func requeueLoops() {
        loopsStarted = false
        loopsNeedRestart = true
        host.requeueLoops()
    }

    /// True when sound can be sent now. Otherwise kicks off activation and the off-main engine start and returns
    /// false: the caller drops this cue and the game keeps running.
    private func ensureRunning() -> Bool {
        beginActivationIfNeeded()
        guard sessionActive, !isUnavailable else { return false }
        if engineReady { return true }
        guard !engineStarting else { return false }
        engineStarting = true
        engineStartAttempts += 1
        engineRetryArmed = false
        let epoch = engineEpoch
        host.start(volume: pendingEffectsVolume) { [weak self] ok in
            Task { @MainActor in self?.engineStartFinished(ok: ok, epoch: epoch) }
        }
        return false
    }

    public func play(_ cue: FeelCue) {
        guard ensureRunning() else { return }
        host.play(cue)
    }

    public func updateContinuous(running: Bool, speedFraction: Double, highSpeed: Bool) {
        guard running else { silenceLoops(); return }
        guard ensureRunning() else { return }
        // Engine pitch follows speed (cents), wind fades in at high speed. Placeholder mix values.
        // The mix comes from feel.json placeholderSynthMix.
        let e = mix.engine, w = mix.wind
        let rpm = FeelClipMix.rpm(speedFraction: engineRpmFraction ?? speedFraction, bands: bandRpm)
        host.update(FeelLoopParams(
            pitchCents: Float(speedFraction * e.pitchRangeCents),
            engineVolume: Float(e.volumeAtRest + e.volumeGainAtFullSpeed * speedFraction),
            windVolume: (highSpeed || !w.onlyAtHighSpeed) ? Float(w.volumeAtRest + w.volumeGainAtFullSpeed * speedFraction) : 0,
            bandGains: FeelClipMix.bandWeights(rpm: rpm, bands: bandRpm),
            bandRates: FeelClipMix.bandRates(rpm: rpm, bands: bandRpm),
            clipWindGain: FeelClipMix.windGain(speedFraction: speedFraction),
            skidGain: FeelClipMix.skidGain(slip: rearSlip),
            trafficGain: FeelClipMix.trafficBedGain))
        loopsStarted = true
        loopsNeedRestart = false
    }

    public func setEffectsVolume(_ volume: Double) {
        pendingEffectsVolume = Float(min(max(volume, 0), 1))
        host.setVolume(pendingEffectsVolume)
    }

    public func stopAll() {
        // A pending activation is dropped so it cannot start sound later; a finished one is kept so the next
        // run's first cue is not lost. A failed one may retry once, on the next request.
        if activationTask != nil { invalidateSession() }
        activationFailed = false
        if engineStartFailures == 1 { engineRetryArmed = true }   // the next run retries the engine once
        silenceLoops()
        host.stopOneShots()
    }

    private func silenceLoops() {
        guard loopsStarted else { return }
        host.silenceLoops()
    }

    /// Tests only: waits for the host queue and the main-actor hops it posted.
    func waitUntilIdle() async {
        for _ in 0..<3 {
            await host.flush()
            for _ in 0..<5 { await Task.yield() }
        }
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
        // UI tests (they pass -uiFreshSave) get no audio engine: under the simulator's shared audio server, AVAudioEngine
        // setup can block on an RPC until the system aborts the process (seen as SIGABRT in AURemoteIO::Cleanup).
        #if DEBUG
        let audio: any FeelAudioOutput = UserDefaults.standard.bool(forKey: "uiFreshSave") ? SilentFeelAudio() : SynthFeelAudio(mix: tuning.placeholderSynthMix)
        #else
        let audio: any FeelAudioOutput = SynthFeelAudio(mix: tuning.placeholderSynthMix)
        #endif
        return FeelPlayer(tuning: tuning, mphPerMps: mphPerMps, haptics: CoreHapticsOutput(), audio: audio,
                          systemReduceMotion: system)
    }
}

/// Audio output that does nothing. Used by UI tests so they never touch AVAudioEngine.
@MainActor
final class SilentFeelAudio: FeelAudioOutput {
    func play(_ cue: FeelCue) {}
    func updateContinuous(running: Bool, speedFraction: Double, highSpeed: Bool) {}
    func setEffectsVolume(_ volume: Double) {}
    func stopAll() {}
}
