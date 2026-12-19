// Owner: qa-engineer (starter test written by technical-architect in T-003).
import Testing
import CoreContracts
import CoreTestSupport
@testable import Enforcement

@Suite struct EnforcementTests {
    /// Pins the stub's behaviour: a player at speed past the fake road's limit gets no ticket yet and no
    /// random draws happen. The cameras task replaces these expectations with GDD 4.6 rules.
    @Test func stubIssuesNoTicketsAndDrawsNothing() {
        var model = CameraEnforcer()
        var rng = SeededGenerator.stream(.enforcement, seed: 1)
        var untouched = rng
        let fast = testPlayer(at: Vec3(0, 0, -100), speedMps: 40)
        let events = model.step(testTick(player: fast), police: [], rng: &rng)
        #expect(events.isEmpty)
        #expect(rng.next() == untouched.next())
    }
}
