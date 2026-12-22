// Owner: platform-ui-engineer. T-131: a failing audio engine leaves the game silent but running.
import AVFoundation
import Foundation
import Testing
@testable import GameServices

private struct EngineDown: Error {}

private final class ImmediateSession: FeelAudioSession, @unchecked Sendable {   // stateless fake
    func activate() async -> Bool { true }
}

@MainActor
struct AudioStartFailureTests {
    private func settle() async { for _ in 0..<20 { await Task.yield() } }

    @Test func throwingEngineReportsUnavailableAndRetriesOnce() async throws {
        var starts = 0
        let audio = SynthFeelAudio(mix: try FeelTests.loadTuning().placeholderSynthMix, session: ImmediateSession(),
                                   startEngine: { _ in starts += 1; throw EngineDown() })
        audio.warmUp(); await settle()
        #expect(starts == 0)                       // warm-up never touches the engine
        audio.play(.go)                            // fails: silent, no crash
        audio.updateContinuous(running: true, speedFraction: 0.5, highSpeed: true)
        #expect(starts == 1 && audio.isUnavailable)
        audio.stopAll()                            // next run arms one retry
        #expect(!audio.isUnavailable)
        audio.play(.go)
        #expect(starts == 2 && audio.isUnavailable)
        audio.stopAll()
        audio.play(.go)
        #expect(starts == 2 && audio.isUnavailable)   // gave up; game keeps running silently
    }
}
