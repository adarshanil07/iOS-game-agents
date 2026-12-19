// Owner: qa-engineer (starter test written by technical-architect in T-003).
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

@Suite struct TrafficAITests {
    /// Pins the stub's behaviour on the fake road: no traffic, no events, no ids taken, no random draws.
    /// The traffic task replaces these expectations with GDD 4.3 rules.
    @Test func stubSpawnsNothingAndDrawsNothing() {
        var model = TrafficDirector()
        var rng = SeededGenerator.stream(.traffic, seed: 1)
        var untouched = rng
        var ids = VehicleIDAllocator()
        let events = model.step(testTick(), police: [], ids: &ids, rng: &rng)
        #expect(events.isEmpty)
        #expect(model.vehicles.isEmpty)
        #expect(ids.next == 1)
        #expect(rng.next() == untouched.next())
    }
}
