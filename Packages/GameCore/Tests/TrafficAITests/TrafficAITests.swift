// Owner: qa-engineer (starter test written by technical-architect in T-003).
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

@Suite struct TrafficAITests {
    /// The module runs standalone on a fake road: the separation the architecture requires.
    @Test func stepsOnAFakeRoad() {
        var model = TrafficDirector()
        var rng = SeededGenerator(seed: 1)
        var ids = VehicleIDAllocator(); _ = model.step(testTick(), police: [], ids: &ids, rng: &rng)
    }
}
