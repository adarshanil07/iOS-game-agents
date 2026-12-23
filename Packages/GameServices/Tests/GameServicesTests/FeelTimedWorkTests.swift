// Owner: platform-ui-engineer. T-144: a stalled audio server must leave the game silent, never abort it.
import Foundation
import Testing
@testable import GameServices

struct FeelTimedWorkTests {
    @Test func fastWorkReturnsItsResult() async {
        #expect(await FeelTimedWork.run(timeout: 2) { true })
        #expect(await !FeelTimedWork.run(timeout: 2) { false })
    }

    @Test func blockedWorkTimesOutAsFailure() async {
        let start = Date()
        let ok = await FeelTimedWork.run(timeout: 0.2) { Thread.sleep(forTimeInterval: 1.5); return true }
        #expect(!ok)                                    // the late "true" is ignored
        #expect(Date().timeIntervalSince(start) < 1.2)  // the caller did not wait for the blocked thread
    }

    @MainActor @Test func mediaServicesResetReactivatesAndClearsFailures() async throws {
        let audio = SynthFeelAudio(mix: try FeelTests.loadTuning().placeholderSynthMix, session: GatedSession(),
                                   fakeStart: { throw CocoaError(.fileReadUnknown) })
        audio.handleMediaServicesReset()
        #expect(audio.engineStartFailures == 0 && !audio.isUnavailable && !audio.engineReady)
    }
}
