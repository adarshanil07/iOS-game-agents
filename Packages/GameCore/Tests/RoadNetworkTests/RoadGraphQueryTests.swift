// Owner: gameplay-engineer (T-022). Lane, pose, limit, signal, route queries on the synthetic section.
import Testing
import CoreContracts
@testable import RoadNetwork

@Suite struct RoadGraphQueryTests {
    let graph: RoadGraph

    init() throws { graph = try RoadGraph(sections: [SyntheticRoute.section()]) }

    @Test func locateAndPoseRoundTripWithinOneCentimetre() throws {
        for road in ["A", "B", "O"] {
            let id = RoadID(road)
            for lane in 0..<graph.lanes(of: id).count {
                for d in stride(from: 5.0, through: graph.length(of: id) - 5, by: 37.5) {
                    let ref = LaneRef(road: id, lane: lane)
                    let pose = try #require(graph.pose(on: ref, atDistance: d))
                    let back = try #require(graph.locate(pose.position, maxDistance: 1))
                    #expect(back.lane == ref)
                    #expect(abs(back.distance - d) < 0.01)
                    #expect(abs(back.lateralOffset) < 0.01)
                }
            }
        }
    }

    @Test func laneZeroIsLeftOfTheCentreLineAndLateralIsPositiveRight() throws {
        let left = try #require(graph.pose(on: LaneRef(road: "A", lane: 0), atDistance: 100))
        let right = try #require(graph.pose(on: LaneRef(road: "A", lane: 2), atDistance: 100))
        #expect(abs(left.position.x - -3.65) < 1e-9)      // heading north, left is west (-X)
        #expect(abs(right.position.x - 3.65) < 1e-9)
        #expect(left.yaw == 0)
        let loc = try #require(graph.locate(Vec3(-3.65 + 0.4, 0, -100), maxDistance: 1))
        #expect(loc.lane.lane == 0)
        #expect(abs(loc.lateralOffset - 0.4) < 1e-9)
    }

    @Test func headingFollowsTheRoadAroundTheCorner() throws {
        let east = try #require(graph.pose(on: LaneRef(road: "B", lane: 0), atDistance: 50))
        #expect(abs(east.yaw - -Double.pi / 2) < 1e-9)    // east = yaw -pi/2 (west is +pi/2)
        // Heading east, the left lane is north (-Z).
        #expect(abs(east.position.z - (-500 - 1.75)) < 1e-9)
    }

    @Test func locateRejectsPointsOffTheRoad() {
        #expect(graph.locate(Vec3(200, 0, 200), maxDistance: 5) == nil)
        #expect(graph.locate(Vec3(-5.5 - 4, 0, -100), maxDistance: 2) == nil)
        #expect(graph.locate(Vec3(-5.5 - 1.5, 0, -100), maxDistance: 2) != nil)
    }

    @Test func poseRejectsUnknownLanesAndRoads() {
        #expect(graph.pose(on: LaneRef(road: "A", lane: 3), atDistance: 0) == nil)
        #expect(graph.pose(on: LaneRef(road: "A", lane: -1), atDistance: 0) == nil)
        #expect(graph.pose(on: LaneRef(road: "nope", lane: 0), atDistance: 0) == nil)
    }

    @Test func lengthsAndLanes() {
        #expect(abs(graph.length(of: "A") - 500) < 1e-9)
        #expect(abs(graph.length(of: "B") - 600) < 1e-9)
        #expect(graph.length(of: "nope") == 0)
        #expect(graph.lanes(of: "A").count == 3)
        #expect(graph.lanes(of: "B").count == 2)
        #expect(graph.lanes(of: "nope").isEmpty)
    }

    @Test func speedLimitChangesAtTheSpanBoundary() {
        #expect(graph.speedLimitMph(on: "A", atDistance: 0) == 30)
        #expect(graph.speedLimitMph(on: "A", atDistance: 199.9) == 30)
        #expect(graph.speedLimitMph(on: "A", atDistance: 200) == 50)
        #expect(graph.speedLimitMph(on: "A", atDistance: 500) == 50)
        #expect(graph.speedLimitMph(on: "B", atDistance: 300) == 40)
        #expect(graph.speedLimitMph(on: "nope", atDistance: 0) == RoadGraph.unknownRoadLimitMph)
    }

    @Test func successorsFollowJunctionLinks() {
        #expect(graph.successors(of: LaneRef(road: "A", lane: 0)) == [LaneRef(road: "B", lane: 0)])
        #expect(graph.successors(of: LaneRef(road: "A", lane: 2)) == [LaneRef(road: "B", lane: 1)])
        #expect(graph.successors(of: LaneRef(road: "B", lane: 0)).isEmpty)
        #expect(graph.successors(of: LaneRef(road: "A", lane: 9)).isEmpty)
    }

    @Test func blockedSideRoadHasNoSuccessorsAndStopsAtItsBlock() throws {
        // S is cut at 200 m: its link back onto A is dropped (a blocked road leads nowhere).
        #expect(graph.successors(of: LaneRef(road: "S", lane: 0)).isEmpty)
        #expect(abs(graph.length(of: "S") - 200) < 1e-9)
        #expect(abs(graph.geometricLength(of: "S") - 300) < 1e-9)
        #expect(graph.locate(Vec3(-100, 0, -300), maxDistance: 1)?.lane.road == "S")
        #expect(graph.locate(Vec3(-250, 0, -300), maxDistance: 5) == nil)
    }

    @Test func signalControlsEveryLaneOfItsRoad() throws {
        let s = try #require(graph.signal(controlling: LaneRef(road: "B", lane: 1)))
        #expect(s.id == "sg1")
        #expect(s.stopLineDistance == 20)
        #expect(graph.signal(controlling: LaneRef(road: "A", lane: 0)) == nil)
        #expect(graph.signal(controlling: LaneRef(road: "B", lane: 2)) == nil)
    }

    @Test func routePositionGivesDistanceLateralFlagsAndYaw() throws {
        let onA = try #require(graph.routePosition(of: Vec3(1.0, 0, -100)))
        #expect(abs(onA.distanceAlongMetres - 100) < 1e-9)
        #expect(abs(onA.lateralMetres - 1.0) < 1e-9)
        #expect(onA.onRouteCarriageway && !onA.onSideRoad)
        #expect(onA.routeYaw == 0)
        let onB = try #require(graph.routePosition(of: Vec3(100, 0, -500)))
        #expect(abs(onB.distanceAlongMetres - 600) < 1e-9)
        #expect(abs(onB.routeYaw - -Double.pi / 2) < 1e-9)
    }

    @Test func routePositionFlagsSideRoadAndOpposingCarriageway() throws {
        let side = try #require(graph.routePosition(of: Vec3(-100, 0, -300)))
        #expect(side.onSideRoad && !side.onRouteCarriageway)
        #expect(abs(side.distanceAlongMetres - 300) < 1)
        let opposite = try #require(graph.routePosition(of: Vec3(12, 0, -100)))
        #expect(!opposite.onRouteCarriageway && !opposite.onSideRoad)
        #expect(opposite.routeYaw == 0)    // route heading, so a car heading south there is wrong-way
        #expect(graph.routePosition(of: Vec3(5000, 0, 5000)) == nil)
    }

    @Test func opposingCarriagewayIsPairedWithTheRouteRoad() {
        #expect(graph.opposingRoads(of: "A") == ["O"])
        #expect(graph.opposingRoads(of: "O") == ["A"])
        #expect(graph.opposingRoads(of: "B").isEmpty)
    }

    @Test func roleAndRouteOffsets() {
        #expect(graph.role(of: "S") == .sideRoad)
        #expect(graph.routeOffset(of: "A") == 0)
        #expect(abs((graph.routeOffset(of: "B") ?? -1) - 500) < 1e-9)
        #expect(graph.routeOffset(of: "O") == nil)
    }
}
