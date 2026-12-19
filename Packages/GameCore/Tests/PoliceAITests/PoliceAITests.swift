// Owner: qa-engineer (starter test written by technical-architect in T-003).
import Testing
import CoreContracts
import CoreTestSupport
@testable import PoliceAI

@Suite struct PoliceAITests {
    /// The module runs standalone on a fake road: the separation the architecture requires.
    @Test func stepsOnAFakeRoad() {
        var model = PoliceDirector()
        var rng = SeededGenerator(seed: 1)
        var ids = VehicleIDAllocator(); _ = model.step(testTick(), traffic: [], ids: &ids, rng: &rng)
    }
}
