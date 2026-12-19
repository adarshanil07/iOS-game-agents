// Owner: qa-engineer (starter test written by technical-architect in T-003).
import Testing
import CoreContracts
import CoreTestSupport
@testable import Enforcement

@Suite struct EnforcementTests {
    /// The module runs standalone on a fake road: the separation the architecture requires.
    @Test func stepsOnAFakeRoad() {
        var model = CameraEnforcer()
        var rng = SeededGenerator(seed: 1)
        _ = model.step(testTick(), police: [], rng: &rng)
    }
}
