// Owner: gameplay-engineer (T-063). Which lane traffic carries on in at a road joint, and which lanes end.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

/// Road "a" (3 lanes) runs north from z = 0 to -100; road "b" (2 lanes, centred on the same line) carries on to -200; road "side"
/// starts at the end of "a" and runs east. Successors are whatever the test sets.
struct JointRoad: RoadQuerying {
    var successorTable: [LaneRef: [LaneRef]] = [:]
    let laneWidth = 3.65
    let cameras: [CameraData] = []
    var routeLengthMetres: Double { 200 }
    var startPose: Pose { Pose(position: .zero, yaw: 0) }
    func count(_ road: RoadID) -> Int { road == "a" ? 3 : road == "b" ? 2 : road == "side" ? 1 : 0 }
    func centreX(_ road: RoadID, _ lane: Int) -> Double { -Double(count(road)) * laneWidth / 2 + laneWidth * (Double(lane) + 0.5) }
    func locate(_ position: Vec3, maxDistance: Double) -> RoadLocation? { nil }
    func pose(on lane: LaneRef, atDistance d: Double) -> Pose? {
        guard (0..<count(lane.road)).contains(lane.lane) else { return nil }
        switch lane.road {
        case "a": return Pose(position: Vec3(centreX("a", lane.lane), 0, -min(max(d, 0), 100)), yaw: 0)
        case "b": return Pose(position: Vec3(centreX("b", lane.lane), 0, -100 - min(max(d, 0), 100)), yaw: 0)
        default: return Pose(position: Vec3(min(max(d, 0), 100), 0, -100), yaw: -Double.pi / 2)
        }
    }
    func length(of road: RoadID) -> Double { count(road) > 0 ? 100 : 0 }
    func lanes(of road: RoadID) -> [LaneInfo] { Array(repeating: LaneInfo(kind: .general, widthMetres: laneWidth), count: count(road)) }
    func successors(of lane: LaneRef) -> [LaneRef] { successorTable[lane] ?? [] }
    func speedLimitMph(on road: RoadID, atDistance distance: Double) -> Int { 50 }
    func signal(controlling lane: LaneRef) -> (id: SignalID, stopLineDistance: Double)? { nil }
    func lineOfSight(from: Vec3, to: Vec3) -> Bool { true }
    func isUnderCover(_ position: Vec3) -> Bool { false }
    func routePosition(of position: Vec3) -> RoutePosition? { nil }
}

@Suite struct TrafficJointRulesTests {
    func lane(_ road: RoadID, _ n: Int) -> LaneRef { LaneRef(road: road, lane: n) }

    /// 3 lanes to 2, both centred: lanes 0 and 1 are the same distance from b's lane 0, so lane 1 (the higher) ends.
    var road: JointRoad {
        var r = JointRoad()
        r.successorTable[lane("a", 0)] = [lane("b", 0)]
        r.successorTable[lane("a", 1)] = [lane("b", 0)]
        r.successorTable[lane("a", 2)] = [lane("b", 1)]
        return r
    }

    @Test("T-063: traffic carries on in the successor that starts nearest, even when a side road is listed first")
    func nearestSuccessorWinsOverListOrder() throws {
        var r = road
        r.successorTable[lane("a", 2)] = [lane("side", 0), lane("b", 1)]
        let next = try #require(TrafficDirector.continuation(of: lane("a", 2), on: r))
        #expect(next.next == lane("b", 1))
        #expect(abs(next.offset - r.laneWidth / 2) < 1e-9, "the lane's end lies half a lane to the right of b's lane 1 centre")
    }

    @Test("T-063: a road with no successor in line carries on nowhere")
    func sideRoadOnlyIsNoContinuation() {
        var r = road
        r.successorTable[lane("a", 2)] = [lane("side", 0)]
        #expect(TrafficDirector.continuation(of: lane("a", 2), on: r) == nil)
    }

    @Test("T-063: of two lanes that carry on to the same lane the lower one lasts and the other ends; its escape is the lane that lasts")
    func laneThatEndsAndWhereItGoes() {
        let r = road
        #expect(!TrafficDirector.laneEnds(lane("a", 0), on: r))
        #expect(TrafficDirector.laneEnds(lane("a", 1), on: r))
        #expect(!TrafficDirector.laneEnds(lane("a", 2), on: r))
        #expect(TrafficDirector.escapeLane(from: lane("a", 1), on: r) == 0)
    }
}
