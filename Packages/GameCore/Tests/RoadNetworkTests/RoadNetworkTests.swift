// Owner: qa-engineer (starter test written by technical-architect in T-003).
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import RoadNetwork

@Suite struct RoadNetworkTests {
    func fixture() throws -> RouteSectionData {
        try JSONDecoder().decode(RouteSectionData.self, from: Fixtures.minimalRouteData)
    }

    @Test func emptyGraphHasNoRoute() {
        let graph = RoadGraph(sections: [])
        #expect(graph.sections.isEmpty)
        #expect(graph.routeLengthMetres == 0)
        #expect(graph.startPose == nil)
    }

    @Test func startAndLengthComeFromRouteData() throws {
        let section = try fixture()
        let graph = RoadGraph(sections: [section])
        let start = try #require(graph.startPose)
        #expect(start.position == Vec3(1.8, 0, -5))
        #expect(graph.routeLengthMetres == 1185)
    }

    @Test func chainedSectionsAddUp() throws {
        let section = try fixture()
        var second = section
        second.section = "t1s2"
        second.routePath.lengthMetres = 815
        let graph = RoadGraph(sections: [section, second])
        #expect(graph.routeLengthMetres == 2000)
        #expect(graph.startPose == section.routePath.start)
    }
}
