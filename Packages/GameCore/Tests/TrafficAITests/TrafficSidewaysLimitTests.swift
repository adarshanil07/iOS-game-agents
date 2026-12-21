// Owner: gameplay-engineer (T-095 fix). A road corner never moves a traffic car sideways faster than a normal lane change.
import Testing
import CoreContracts
@testable import TrafficAI

@Suite struct TrafficSidewaysLimitTests {
    @Test func aSidewaysJumpAtAKinkIsPaidOffInSteps() {
        let old = Pose(position: Vec3(0, 0, 0), yaw: 0)
        var pose = old
        var jump = Pose(position: Vec3(-0.5, 0, -0.36), yaw: 0)
        let cap = 0.05
        var steps = 0
        while steps < 20 {
            pose = TrafficDirector.limitedSideways(from: pose, to: jump, maxStep: cap)
            steps += 1
            jump.position.z -= 0.36
            if abs(pose.position.x - jump.position.x) < 1e-9 { break }
        }
        #expect(steps > 5)   // not in one tick
        #expect(abs(pose.position.x - jump.position.x) < 1e-9)
        // The first tick moved no more than the cap sideways.
        let first = TrafficDirector.limitedSideways(from: old, to: Pose(position: Vec3(-0.5, 0, -0.36), yaw: 0), maxStep: cap)
        #expect(abs(first.position.x) <= cap + 1e-12 && first.position.z == -0.36)
    }

    @Test func aPlacementBeyondThePlacementLimitIsLeftAlone() {
        let far = Pose(position: Vec3(40, 0, -300), yaw: 0.3)
        #expect(TrafficDirector.limitedSideways(from: Pose(position: Vec3(0, 0, 0), yaw: 0), to: far, maxStep: 0.05).position == far.position)
        let justOver = Pose(position: Vec3(TrafficDirector.placementMetres + 0.5, 0, 0), yaw: 0)
        #expect(TrafficDirector.limitedSideways(from: Pose(position: Vec3(0, 0, 0), yaw: 0), to: justOver, maxStep: 0.05).position == justOver.position)
    }

    @Test(arguments: [2.0, 3.5, 5.0])
    func aTwoToFiveMetreSidewaysMoveIsCappedNotTreatedAsAPlacement(metres: Double) {
        let old = Pose(position: Vec3(0, 0, 0), yaw: 0)
        let out = TrafficDirector.limitedSideways(from: old, to: Pose(position: Vec3(-metres, 0, -0.3), yaw: 0), maxStep: 0.05)
        #expect(abs(out.position.x) <= 0.05 + 1e-12)       // sideways part capped
        #expect(out.position.z == -0.3)                    // along-road part kept
        #expect(TrafficDirector.placementMetres > 5)
    }

    @Test func theCapNeverFiresOnAStraightRoadInFiveMinutes() throws {
        let probe = SidewaysCapProbe()
        try SidewaysCapProbe.$current.withValue(probe) {
            var harness = try Harness(tuning: realTrafficTuning(), playerSpeed: 20, viewRange: 400)
            for _ in 0..<(5 * 60 * 60) { harness.step() }
            #expect(!harness.director.vehicles.isEmpty)
        }
        #expect(probe.count == 0)
    }
}
