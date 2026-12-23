// Owner: platform-ui-engineer. T-131: audio engine work stays off the main thread; a failing engine leaves the game silent but running.
import AVFoundation
import Foundation
import Testing
@testable import GameServices

private struct EngineDown: Error {}

private struct ImmediateSession: FeelAudioSession {   // stateless fake
    func activate() async -> Bool { true }
}

/// Fails (false, as a timeout does) until told to succeed.
private final class FlakySession: FeelAudioSession, @unchecked Sendable {   // state guarded by the lock
    private let lock = NSLock()
    private var _ok = false
    private var _calls = 0
    var calls: Int { lock.withLock { _calls } }
    func succeed() { lock.withLock { _ok = true } }
    func activate() async -> Bool { lock.withLock { _calls += 1; return _ok } }
}

/// Records engine starts and whether each ran on the main thread.
private final class StartRecorder: @unchecked Sendable {   // state guarded by the lock
    private let lock = NSLock()
    private var _starts = 0
    private var _mainThreadStarts = 0
    var starts: Int { lock.withLock { _starts } }
    var mainThreadStarts: Int { lock.withLock { _mainThreadStarts } }
    func record() { lock.withLock { _starts += 1; if Thread.isMainThread { _mainThreadStarts += 1 } } }
}

@MainActor
struct AudioStartFailureTests {
    private func settle() async { for _ in 0..<20 { await Task.yield() } }

    private func make(_ recorder: StartRecorder, fail: Bool) throws -> SynthFeelAudio {
        SynthFeelAudio(mix: try FeelTests.loadTuning().placeholderSynthMix, session: ImmediateSession(),
                       fakeStart: { recorder.record(); if fail { throw EngineDown() } })
    }

    @Test func throwingEngineReportsUnavailableAndRetriesOnce() async throws {
        let recorder = StartRecorder()
        let audio = try make(recorder, fail: true)
        audio.warmUp(); await settle()
        #expect(recorder.starts == 0)              // warm-up never touches the engine
        audio.play(.go)                            // dropped; starts the engine off-main, which fails: silent, no crash
        audio.updateContinuous(running: true, speedFraction: 0.5, highSpeed: true)   // start already in flight
        await audio.waitUntilIdle()
        #expect(recorder.starts == 1 && audio.isUnavailable)
        audio.stopAll()                            // next run arms one retry
        #expect(!audio.isUnavailable)
        audio.play(.go)
        await audio.waitUntilIdle()
        #expect(recorder.starts == 2 && audio.isUnavailable)
        audio.stopAll()
        audio.play(.go)
        await audio.waitUntilIdle()
        #expect(recorder.starts == 2 && audio.isUnavailable)   // gave up; game keeps running silently
    }

    @Test func failedActivationStaysSilentAndRearmsOnWarmUp() async throws {
        let recorder = StartRecorder()
        let session = FlakySession()
        let audio = SynthFeelAudio(mix: try FeelTests.loadTuning().placeholderSynthMix, session: session,
                                   fakeStart: { recorder.record() })
        audio.warmUp(); await settle()
        audio.play(.go)
        audio.updateContinuous(running: true, speedFraction: 1, highSpeed: true)
        await audio.waitUntilIdle()
        #expect(!audio.sessionActive && !audio.engineReady && recorder.starts == 0 && session.calls == 1)
        session.succeed()
        audio.warmUp(); await settle()                 // re-armed
        #expect(session.calls == 2 && audio.sessionActive)
        audio.play(.go)
        await audio.waitUntilIdle()
        #expect(audio.engineReady && recorder.starts == 1)
    }

    @Test func engineStartRunsOffTheMainThread() async throws {
        let recorder = StartRecorder()
        let audio = try make(recorder, fail: false)
        audio.warmUp(); await settle()
        audio.play(.go)
        await audio.waitUntilIdle()
        #expect(recorder.starts == 1 && recorder.mainThreadStarts == 0)
        #expect(audio.engineReady)
    }

    @Test func warmUpBuildsNoEngineGraph() async throws {
        let recorder = StartRecorder()
        let audio = try make(recorder, fail: false)
        audio.warmUp(); audio.warmUp(); await settle()
        await audio.waitUntilIdle()
        #expect(recorder.starts == 0 && audio.engineStartAttempts == 0 && !audio.engineReady)
    }

    @Test func cuesBeforeReadyAreDropped() async throws {
        let recorder = StartRecorder()
        let audio = try make(recorder, fail: false)
        audio.warmUp(); await settle()
        audio.play(.go)                                   // engine not ready: dropped
        audio.updateContinuous(running: true, speedFraction: 1, highSpeed: true)
        #expect(!audio.engineReady && !audio.loopsStarted)   // nothing reached the loops either
        await audio.waitUntilIdle()
        #expect(audio.engineReady)
        audio.updateContinuous(running: true, speedFraction: 1, highSpeed: true)   // ready now: accepted
        #expect(audio.loopsStarted)
    }
}
