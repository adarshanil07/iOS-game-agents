// Owner: platform-ui-engineer (tests for own code). GDD section 8, feel.json.
import AVFoundation
import CoreContracts
import Foundation
import Testing
@testable import GameServices

@MainActor
final class FakeHaptics: FeelHapticOutput {
    var plays: [(intensity: Double, sharpness: Double, seconds: Double)] = []
    func play(intensity: Double, sharpness: Double, seconds: Double) { plays.append((intensity, sharpness, seconds)) }
}

@MainActor
final class FakeAudio: FeelAudioOutput {
    var cues: [FeelCue] = []
    var continuous: [(running: Bool, fraction: Double, high: Bool)] = []
    var volume: Double?
    var slips: [Double] = []
    var rpmFractions: [Double?] = []
    func setRearSlip(_ slip: Double) { slips.append(slip) }
    func setEngineRpmFraction(_ fraction: Double?) { rpmFractions.append(fraction) }
    func play(_ cue: FeelCue) { cues.append(cue) }
    func updateContinuous(running: Bool, speedFraction: Double, highSpeed: Bool) { continuous.append((running, speedFraction, highSpeed)) }
    func setEffectsVolume(_ volume: Double) { self.volume = volume }
    func stopAll() {}
}

@Suite struct FeelTests {
    static func loadTuning() throws -> FeelTuning {
        // Packages/GameServices/Tests/GameServicesTests/FeelTests.swift -> repo root is 5 levels up.
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        return try TuningLoader(source: .directory(url.appending(path: "data/tuning"))).load(FeelTuning.self)
    }

    static func contact(_ severity: GameEvent.Contact.Severity) -> GameEvent {
        .contact(.init(severity: severity, other: .barrier, relativeSpeedMps: 5, position: .zero))
    }

    @MainActor static func player(reduce: Bool = false, system: Bool = false) throws -> (FeelPlayer, FakeHaptics, FakeAudio) {
        let h = FakeHaptics(), a = FakeAudio()
        let p = FeelPlayer(tuning: try loadTuning(), mphPerMps: 2.236_94, haptics: h, audio: a, systemReduceMotion: { system })
        p.setReduceMotion(reduce)
        return (p, h, a)
    }

    @Test func realFeelJsonDecodesAndCoversEveryCue() throws {
        let t = try Self.loadTuning()
        for cue in FeelCue.allCases { #expect(t.events[cue.rawValue] != nil, "missing \(cue.rawValue)") }
        for event in t.events.values { #expect(event.haptic == "none" || t.haptics[event.haptic] != nil) }
        #expect(t.speedEffects.speedLinesFromMps > 0 && t.speedEffects.maxMotionBlurAtMps > t.speedEffects.motionBlurFromMps)
    }

    @Test func eventsMapToCuesInOrderWithoutDuplicates() {
        let nm = GameEvent.NearMiss(vehicle: VehicleID(3), gapMetres: 0.6, points: 225, chain: 5, multiplier: 1.5)
        let cues = FeelPlanner.cues(for: [.countdown(secondsLeft: 3), .go, .nearMiss(nm), .chainBroken(length: 5),
                                          Self.contact(.scrape), Self.contact(.crash), Self.contact(.wreck),
                                          .cameraWarning(.init(camera: "c", type: .fixedSpeed, distanceMetres: 300, limitMph: 40)),
                                          .cameraBeep("c", distanceMetres: 300), .cameraFlash("c"), .boostStarted,
                                          .vehicleSpawned(VehicleID(1))])
        #expect(cues == [.countdownTick, .go, .nearMiss, .chainUp, .chainBreak, .scrape, .crash, .wreck,
                         .cameraWarning, .cameraFlash, .boostStart])
    }

    @Test func cameraPassedHasNoCue() {
        #expect(FeelPlanner.cues(for: [.cameraPassed("cam-1")]).isEmpty)
    }

    @Test func synthMixComesFromFeelJson() throws {
        let m = try Self.loadTuning().placeholderSynthMix
        #expect(m.engine.pitchRangeCents == 1200 && m.engine.volumeAtRest == 0.3 && m.wind.onlyAtHighSpeed)
    }

    @Test func firstNearMissOfAChainHasNoChainUp() {
        let nm = GameEvent.NearMiss(vehicle: VehicleID(3), gapMetres: 0.6, points: 100, chain: 1, multiplier: 1)
        #expect(FeelPlanner.cues(for: [.nearMiss(nm)]) == [.nearMiss])
    }

    @Test func reduceMotionRemovesShakeFovAndSlowMoAndSoftensFlash() throws {
        let t = try Self.loadTuning()
        let crashOn = try #require(FeelPlanner.visual(for: .crash, tuning: t, reduceMotion: false))
        let crashT = try #require(t.events["crash"])
        #expect(crashOn.shakeMetres == crashT.shake && crashOn.fovKickDegrees == crashT.fovKick)
        let crashOff = try #require(FeelPlanner.visual(for: .crash, tuning: t, reduceMotion: true))
        #expect(crashOff.shakeMetres == 0 && crashOff.fovKickDegrees == 0 && crashOff.fovKickSeconds == 0)
        let flashOn = try #require(FeelPlanner.visual(for: .cameraFlash, tuning: t, reduceMotion: false))
        let flashOff = try #require(FeelPlanner.visual(for: .cameraFlash, tuning: t, reduceMotion: true))
        let flashT = try #require(t.events["cameraFlash"]?.screenFlashAlpha)
        #expect(flashOn.flashAlpha == flashT && flashOff.flashAlpha == min(flashT, t.reduceMotion.screenFlashAlpha))
        let finishOn = try #require(FeelPlanner.visual(for: .finish, tuning: t, reduceMotion: false))
        let finishOff = try #require(FeelPlanner.visual(for: .finish, tuning: t, reduceMotion: true))
        let finishT = try #require(t.events["finish"])
        #expect(finishOn.slowMoSeconds == finishT.slowMoSeconds && finishOn.slowMoTimeScale == finishT.slowMoTimeScale)
        #expect(finishOff.slowMoSeconds == 0 && finishOff.slowMoTimeScale == 1)
        #expect(flashOff.popupFadeOnly && !flashOn.popupFadeOnly)
    }

    @Test func speedLayersFollowThresholdsAndReduceMotion() throws {
        let t = try Self.loadTuning()
        let slow = FeelPlanner.speedState(speedMps: 20, tuning: t, reduceMotion: false)
        #expect(!slow.speedLines && !slow.motionBlur && slow.motionBlurAmount == 0)
        let fast = FeelPlanner.speedState(speedMps: 48, tuning: t, reduceMotion: false)
        #expect(fast.speedLines && fast.motionBlur && fast.fovWidening)
        let se = t.speedEffects
        #expect(abs(fast.motionBlurAmount - min(max((48 - se.motionBlurFromMps) / (se.maxMotionBlurAtMps - se.motionBlurFromMps), 0), 1)) < 0.001)
        let calm = FeelPlanner.speedState(speedMps: 48, tuning: t, reduceMotion: true)
        #expect(!calm.speedLines && !calm.motionBlur && !calm.fovWidening)
    }

    @Test func strongestHapticWinsAndNoneIsSilent() throws {
        let t = try Self.loadTuning()
        let h = try #require(FeelPlanner.strongestHaptic(of: [.nearMiss, .wreck, .crash], tuning: t))
        let wreckT = try #require(t.events["wreck"])
        #expect(h.level == t.haptics[wreckT.haptic] && h.seconds == wreckT.hapticSeconds)
        #expect(FeelPlanner.strongestHaptic(of: [.chainBreak, .cameraWarning], tuning: t) == nil)
    }

    @MainActor @Test func playerPlaysSoundHapticAndVisualAndHonoursToggle() throws {
        let (p, h, a) = try Self.player()
        var visuals: [FeelVisualEffect] = []
        p.onVisualEffect = { visuals.append($0) }
        p.react(events: [Self.contact(.crash)], speedMps: 10, running: true)
        #expect(a.cues == [.crash])
        let crashT = try #require(Self.loadTuning().events["crash"])
        let level = try #require(Self.loadTuning().haptics[crashT.haptic])
        #expect(h.plays.count == 1 && h.plays[0].intensity == level.intensity && h.plays[0].seconds == crashT.hapticSeconds)
        #expect(visuals.map(\.cue) == [.crash])
        p.setHapticsEnabled(false)
        p.react(events: [Self.contact(.wreck)], speedMps: 10, running: true)
        #expect(h.plays.count == 1)          // toggle off: no new haptic, sound still plays
        #expect(a.cues == [.crash, .wreck])
    }

    @MainActor @Test func systemOrInGameReduceMotionStripsVisuals() throws {
        for (inGame, system) in [(true, false), (false, true)] {
            let (p, _, _) = try Self.player(reduce: inGame, system: system)
            var visuals: [FeelVisualEffect] = []
            p.onVisualEffect = { visuals.append($0) }
            p.react(events: [Self.contact(.wreck)], speedMps: 0, running: true)
            #expect(p.reduceMotion)
            #expect(visuals.first?.shakeMetres == 0)
        }
    }

    @MainActor @Test func continuousLayersTrackSpeedAndRunPhase() throws {
        let (p, _, a) = try Self.player()
        let t = try Self.loadTuning()
        p.react(events: [], speedMps: 48, running: true)
        p.react(events: [], speedMps: 10, running: false)
        #expect(a.continuous[0].running && a.continuous[0].high && abs(a.continuous[0].fraction - min(48 / t.speedEffects.maxMotionBlurAtMps, 1)) < 0.001)
        #expect(!a.continuous[1].running && !a.continuous[1].high)
        p.setEffectsVolume(0.5)
        #expect(a.volume == 0.5)
    }

    @Test func placeholderSynthProducesAudibleBufferForEveryCue() throws {
        for cue in FeelCue.allCases {
            let buffer = try #require(PlaceholderSynth.buffer(PlaceholderSynth.spec(for: cue)))
            #expect(buffer.frameLength > 0)
            let samples = UnsafeBufferPointer(start: try #require(buffer.floatChannelData?[0]), count: Int(buffer.frameLength))
            #expect(samples.contains { abs($0) > 0.01 }, "\(cue) is silent")
            #expect(samples.allSatisfy { $0.isFinite && abs($0) <= 1 })
        }
    }

    @Test func heatUpOnlyWhenHeatRisesAndMeterTickAndTapAreUnmapped() {
        var heat = 0
        #expect(FeelPlanner.cues(for: [.heatChanged(1)], lastHeat: &heat) == [.heatUp])
        #expect(FeelPlanner.cues(for: [.heatChanged(2)], lastHeat: &heat) == [.heatUp])
        #expect(FeelPlanner.cues(for: [.heatChanged(1)], lastHeat: &heat) == [])   // cooling is silent
        #expect(FeelPlanner.cues(for: [.heatChanged(1)], lastHeat: &heat) == [])   // unchanged is silent
        #expect(heat == 1)
        var pursuit = 0
        _ = FeelPlanner.cues(for: [.pursuitStarted(heat: 3)], lastHeat: &pursuit)
        #expect(pursuit == 3)
    }

    @MainActor @Test func playerTracksHeatAcrossTicks() throws {
        let (p, _, a) = try Self.player()
        p.react(events: [.heatChanged(2)], speedMps: 0, running: true)
        p.react(events: [.heatChanged(1)], speedMps: 0, running: true)
        #expect(a.cues == [.heatUp])
    }

    @MainActor @Test func unchangedContinuousInputsDoNotReachAudio() throws {
        let (p, _, a) = try Self.player()
        p.react(events: [], speedMps: 30, running: true)
        p.react(events: [], speedMps: 30.001, running: true)
        p.react(events: [], speedMps: 30, running: true)
        #expect(a.continuous.count == 1)
        p.react(events: [], speedMps: 45, running: true)
        #expect(a.continuous.count == 2)
        p.stopAll()
        p.react(events: [], speedMps: 45, running: true)   // loops were stopped: must re-assert
        #expect(a.continuous.count == 3)
    }

    @MainActor @Test func reduceMotionIsReadOnlyWhenCuesExist() throws {
        var reads = 0
        let p = FeelPlayer(tuning: try Self.loadTuning(), mphPerMps: 2.236_94, haptics: FakeHaptics(), audio: FakeAudio(),
                           systemReduceMotion: { reads += 1; return false })
        p.react(events: [], speedMps: 10, running: true)
        #expect(reads == 0)
        p.react(events: [.go], speedMps: 10, running: true)
        #expect(reads == 1)
    }

    @MainActor @Test func steadySpeedResendsContinuousAfterAudioReset() throws {
        final class Resettable: FeelAudioOutput {
            var updates = 0
            var needsContinuousRefresh = false
            func play(_ cue: FeelCue) {}
            func updateContinuous(running: Bool, speedFraction: Double, highSpeed: Bool) { updates += 1; needsContinuousRefresh = false }
            func setEffectsVolume(_ volume: Double) {}
            func stopAll() {}
        }
        let spy = Resettable()
        let p = FeelPlayer(tuning: try Self.loadTuning(), mphPerMps: 2.236_94, haptics: FakeHaptics(), audio: spy, systemReduceMotion: { false })
        p.react(events: [], speedMps: 30, running: true)
        p.react(events: [], speedMps: 30, running: true)
        #expect(spy.updates == 1)
        spy.needsContinuousRefresh = true   // route change dropped the loops
        p.react(events: [], speedMps: 30, running: true)
        #expect(spy.updates == 2)
    }

    @MainActor @Test func rearSlipAndGearboxRpmReachTheAudioOutput() throws {
        let a = FakeAudio()
        let p = FeelPlayer(tuning: try Self.loadTuning(), mphPerMps: 2.236_94, haptics: FakeHaptics(), audio: a, systemReduceMotion: { false })
        p.react(events: [], speedMps: 30, running: true, rearSlip: 0.7, rpmFraction: 0.5)
        #expect(a.slips == [0.7])
        #expect(a.rpmFractions == [0.5])
        // Same speed, new gear (rpm drops): the continuous update is sent again.
        p.react(events: [], speedMps: 30, running: true, rearSlip: 0.7, rpmFraction: 0.3)
        #expect(a.continuous.count == 2)
        p.react(events: [], speedMps: 30, running: true, rearSlip: 9, rpmFraction: nil)
        #expect(a.slips.last == 1 && a.rpmFractions.last! == nil)
    }

    @MainActor @Test func warmUpIsForwardedToAudio() throws {
        final class Spy: FeelAudioOutput {
            var warmed = 0
            func play(_ cue: FeelCue) {}
            func warmUp() { warmed += 1 }
            func updateContinuous(running: Bool, speedFraction: Double, highSpeed: Bool) {}
            func setEffectsVolume(_ volume: Double) {}
            func stopAll() {}
        }
        let spy = Spy()
        let p = FeelPlayer(tuning: try Self.loadTuning(), mphPerMps: 2.236_94, haptics: FakeHaptics(), audio: spy, systemReduceMotion: { false })
        p.warmUp()
        #expect(spy.warmed == 1)
    }

    @MainActor @Test func synthAudioResetRequeuesLoopsAndSurvivesNoDevice() throws {
        let audio = SynthFeelAudio(mix: try Self.loadTuning().placeholderSynthMix, session: GatedSession(), fakeStart: {})
        audio.warmUp()
        audio.warmUp()   // idempotent
        audio.loopsStarted = true
        audio.handleEngineReset()   // route change or interruption: loops must be restartable
        #expect(!audio.loopsStarted)
        audio.loopsStarted = true
        audio.handleInterruption(typeRaw: nil)   // unknown type: ignored
        audio.updateContinuous(running: false, speedFraction: 0, highSpeed: false)
        audio.setEffectsVolume(2)
        audio.stopAll()
    }

    @MainActor @Test func hapticsOutputTracksEngineStateAndNeverCrashesWithoutHardware() {
        let out = CoreHapticsOutput()
        out.play(intensity: 2, sharpness: -1, seconds: 0.05)   // clamps; no-op where unsupported
        out.handleStopped()
        #expect(!out.engineRunning)
        out.handleReset()
        #expect(!out.engineRunning)
        out.play(intensity: 0.5, sharpness: 0.5, seconds: 0.05)
    }
}


// MARK: Audio session ordering (T-068)

/// Fake session whose activation finishes only when the test says so.
final class GatedSession: FeelAudioSession, @unchecked Sendable {   // test fake; state guarded by the lock
    private let lock = NSLock()
    private var waiting: [CheckedContinuation<Bool, Never>] = []
    private var _calls = 0
    var calls: Int { lock.withLock { _calls } }
    func activate() async -> Bool {
        await withCheckedContinuation { c in lock.withLock { _calls += 1; waiting.append(c) } }
    }
    func finish(_ ok: Bool) {
        let pending = lock.withLock { let w = waiting; waiting = []; return w }
        for c in pending { c.resume(returning: ok) }
    }
}

@MainActor
struct AudioSessionOrderingTests {
    private func make(_ session: GatedSession, start: @escaping @Sendable () throws -> Void = {}) throws -> SynthFeelAudio {
        SynthFeelAudio(mix: try FeelTests.loadTuning().placeholderSynthMix, session: session, fakeStart: start)
    }
    private func settle() async { for _ in 0..<20 { await Task.yield() } }

    @Test func engineDoesNotStartBeforeActivationFinishes() async throws {
        let session = GatedSession(); let audio = try make(session)
        audio.warmUp(); await settle()
        audio.play(.go)
        #expect(audio.engineStartAttempts == 0 && !audio.sessionActive)
        session.finish(true); await settle()
        #expect(audio.sessionActive)
        audio.play(.go)
        #expect(audio.engineStartAttempts == 1)
    }

    @Test func repeatedWarmUpsActivateOnce() async throws {
        let session = GatedSession(); let audio = try make(session)
        audio.warmUp(); audio.warmUp(); audio.play(.go); audio.warmUp(); await settle()
        #expect(session.calls == 1)
    }

    @Test func stopAllWhileActivationPendingWins() async throws {
        let session = GatedSession(); let audio = try make(session)
        audio.warmUp(); await settle()
        audio.stopAll()
        session.finish(true); await settle()
        #expect(!audio.sessionActive)
        audio.updateContinuous(running: true, speedFraction: 1, highSpeed: true)
        #expect(audio.engineStartAttempts == 0 && !audio.loopsStarted)
    }

    @Test func failedActivationStaysSilentAndDoesNotRetryPerCue() async throws {
        let session = GatedSession(); let audio = try make(session)
        audio.warmUp(); await settle()
        session.finish(false); await settle()
        audio.play(.go); audio.play(.crash)
        audio.updateContinuous(running: true, speedFraction: 1, highSpeed: true)
        #expect(!audio.sessionActive && audio.engineStartAttempts == 0 && session.calls == 1)
        audio.stopAll()   // run start, pause or leave: one retry allowed
        audio.play(.go); audio.play(.crash); await settle()
        #expect(session.calls == 2)
        session.finish(true); await settle()
        #expect(audio.sessionActive)
    }

    @Test func soundComesBackAfterStopAllWhilePending() async throws {
        let session = GatedSession(); let audio = try make(session, start: {})   // engine start succeeds, no device
        audio.warmUp(); await settle()
        audio.stopAll()
        audio.updateContinuous(running: true, speedFraction: 1, highSpeed: true); await settle()
        #expect(audio.engineStartAttempts == 0 && session.calls == 2)
        session.finish(true); await settle()
        audio.updateContinuous(running: true, speedFraction: 1, highSpeed: true)   // dropped: starts the engine
        await audio.waitUntilIdle()
        audio.updateContinuous(running: true, speedFraction: 1, highSpeed: true)
        #expect(audio.engineStartAttempts == 1 && audio.loopsStarted)
    }

    @Test func stopAllKeepsFinishedActivationSoNextCuePlaysAtOnce() async throws {
        let session = GatedSession(); let audio = try make(session)
        audio.warmUp(); await settle()
        session.finish(true); await settle()
        audio.stopAll()
        #expect(audio.sessionActive)
        audio.play(.go)
        #expect(audio.engineStartAttempts == 1 && session.calls == 1)
    }

    #if os(iOS)
    @Test func interruptionBeganDropsPendingActivationAndEndedReactivates() async throws {
        let session = GatedSession(); let audio = try make(session)
        audio.warmUp(); await settle()
        audio.handleInterruption(typeRaw: AVAudioSession.InterruptionType.began.rawValue)
        session.finish(true); await settle()
        #expect(!audio.sessionActive)
        audio.handleInterruption(typeRaw: AVAudioSession.InterruptionType.ended.rawValue); await settle()
        session.finish(true); await settle()
        #expect(audio.sessionActive)
    }

    @Test func interruptionBeganAndEndedWhilePausedReactivates() async throws {
        let session = GatedSession(); let audio = try make(session)
        audio.warmUp(); await settle()
        session.finish(true); await settle()
        audio.stopAll()   // paused
        audio.handleInterruption(typeRaw: AVAudioSession.InterruptionType.began.rawValue)
        #expect(!audio.sessionActive)
        audio.handleInterruption(typeRaw: AVAudioSession.InterruptionType.ended.rawValue); await settle()
        session.finish(true); await settle()
        #expect(audio.sessionActive)
        audio.play(.go)
        #expect(audio.engineStartAttempts == 1)
    }
    #endif
}
