// Owner: qa-engineer (starter test written by technical-architect in T-003).
import Testing
import CoreContracts
import CoreTestSupport
@testable import PoliceAI

@Suite struct PoliceAITests {
    /// Pins the stub's behaviour on the fake road: no units, no pursuit, no ids taken, no random draws.
    /// The police task replaces these expectations with GDD 4.7 rules.
    @Test func stubHasNoPursuitAndDrawsNothing() {
        var model = PoliceDirector()
        var rng = SeededGenerator.stream(.police, seed: 1)
        var untouched = rng
        var ids = VehicleIDAllocator()
        model.notice([.go])
        let events = model.step(testTick(mode: .shakeTheTail), traffic: [], ids: &ids, rng: &rng)
        #expect(events.isEmpty)
        #expect(model.units.isEmpty)
        #expect(!model.pursuit.active)
        #expect(model.pursuit.heat == 1)
        #expect(ids.next == 1)
        #expect(rng.next() == untouched.next())
    }
}
