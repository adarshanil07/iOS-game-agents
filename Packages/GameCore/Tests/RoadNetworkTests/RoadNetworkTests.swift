// Owner: qa-engineer (starter test written by technical-architect in T-003).
import Testing
import CoreContracts
import CoreTestSupport
@testable import RoadNetwork

@Suite struct RoadNetworkTests {
    @Test func emptyGraphHasNoSections() {
        #expect(RoadGraph(sections: []).sections.isEmpty)
    }

    @Test func straightRoadFakeLocatesLanes() throws {
        let road = StraightRoad(laneCount: 3, laneWidth: 3.5)
        let location = try #require(road.locate(Vec3(road.laneCentreX(2), 0, -100), maxDistance: 2))
        #expect(location.lane.lane == 2)
        #expect(location.distance == 100)
    }
}
