// Owner: gameplay-engineer (T-103). The no-drift run digest must not move when drift and surface scoring exist.
import Foundation
import Testing
import CoreContracts
@testable import GameCore

@Suite struct ScoringGoldenTests {
    /// Pinned on the code before T-103 (a weaving drive on a straight empty road, no drift, no kerb, no verge).
    static let goldenDigest: UInt64 = 7850485502497423028

    static func weavingRun() throws -> (digest: UInt64, events: [GameEvent]) {
        var sim = try runningSim()
        var events: [GameEvent] = []
        for t in 0..<900 {
            let steer = (t / 120) % 2 == 0 ? 0.15 : -0.15
            events += sim.tick(PlayerInput(steer: steer, throttle: 1, brake: t % 400 > 380 ? 0.5 : 0))
        }
        return (Digest.of(sim.state), events)
    }

    @Test func a_run_without_drift_keeps_its_golden_digest_and_emits_no_drift_events() throws {
        let run = try Self.weavingRun()
        #expect(run.digest == Self.goldenDigest)
        #expect(!run.events.contains { if case .driftStarted = $0 { true } else { false } })
    }
}
