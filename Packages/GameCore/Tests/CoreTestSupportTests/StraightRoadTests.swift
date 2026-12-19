// Owner: qa-engineer (starter test written by technical-architect in T-003).
import Testing
import CoreContracts
import CoreTestSupport

/// The shared fake road must itself be right, or every AI test built on it proves nothing.
@Suite struct StraightRoadTests {
    let road = StraightRoad(laneCount: 3, laneWidth: 3.5, lengthMetres: 1000)

    @Test func locatesEachLane() throws {
        for lane in 0..<3 {
            let location = try #require(road.locate(Vec3(road.laneCentreX(lane), 0, -100), maxDistance: 2))
            #expect(location.lane == LaneRef(road: road.road, lane: lane))
            #expect(location.distance == 100)
            #expect(location.lateralOffset == 0)
        }
    }

    @Test func poseAndLocateAgree() throws {
        let pose = try #require(road.pose(on: LaneRef(road: road.road, lane: 1), atDistance: 250))
        let back = try #require(road.locate(pose.position, maxDistance: 1))
        #expect(back.lane.lane == 1)
        #expect(back.distance == 250)
    }

    @Test func rejectsPointsOffTheRoad() {
        #expect(road.locate(Vec3(0, 0, 50), maxDistance: 2) == nil)      // behind the start
        #expect(road.locate(Vec3(40, 0, -100), maxDistance: 2) == nil)   // far to the side
        #expect(road.pose(on: LaneRef(road: road.road, lane: 3), atDistance: 0) == nil)
        #expect(road.pose(on: LaneRef(road: "other", lane: 0), atDistance: 0) == nil)
    }

    @Test func startPoseIsTheMiddleOfTheStartLine() {
        let line = road.startLine
        #expect(road.startPose.position == (line.a + line.b) / 2)
        #expect(road.startPose.position.z == 0)
        // Heading is perpendicular to the line: the line runs along X, the car faces north (yaw 0).
        #expect(road.startPose.yaw == 0)
        #expect(line.a.x == -line.b.x && line.a.z == line.b.z)
        #expect(road.routeLengthMetres == 1000)
    }
}
