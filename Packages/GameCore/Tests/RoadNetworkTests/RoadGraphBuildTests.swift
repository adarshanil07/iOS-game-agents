// Owner: gameplay-engineer (T-022). Construction rules: fail closed, route data becomes the graph.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import RoadNetwork

@Suite struct RoadGraphBuildTests {
    @Test func noSectionsThrows() {
        #expect(throws: RoadGraphError.noSections) { try RoadGraph(sections: []) }
    }

    @Test func emptyRoutePathThrows() {
        var s = SyntheticRoute.section()
        s.routePath.roads = []
        #expect(throws: RoadGraphError.emptyRoute("syn1")) { try RoadGraph(sections: [s]) }
    }

    @Test func routePathNamingAMissingRoadThrows() {
        let s = SyntheticRoute.section(routeRoads: ["A", "Z"])
        #expect(throws: RoadGraphError.unknownRoutePathRoad("Z")) { try RoadGraph(sections: [s]) }
    }

    @Test func routePathNamingANonRouteRoadThrows() {
        let s = SyntheticRoute.section(routeRoads: ["A", "O"])
        #expect(throws: RoadGraphError.unknownRoutePathRoad("O")) { try RoadGraph(sections: [s]) }
    }

    @Test func unknownFormatVersionThrows() {
        var s = SyntheticRoute.section()
        s.formatVersion = 99
        #expect(throws: RoadGraphError.unsupportedFormat(section: "syn1", version: 99)) { try RoadGraph(sections: [s]) }
    }

    @Test func linkToAMissingLaneThrows() {
        var s = SyntheticRoute.section()
        s.junctions[0].links.append(LaneLink(from: LaneRef(road: "A", lane: 0), to: LaneRef(road: "B", lane: 5)))
        #expect(throws: RoadGraphError.badLink("jn1")) { try RoadGraph(sections: [s]) }
    }

    @Test func roadWithOnePointThrows() {
        var s = SyntheticRoute.section()
        s.roads[1].centreline = [Vec3(0, 0, -500)]
        #expect(throws: RoadGraphError.degenerateRoad("B")) { try RoadGraph(sections: [s]) }
    }

    @Test func duplicateRoadThrows() {
        var s = SyntheticRoute.section()
        s.roads.append(s.roads[0])
        #expect(throws: RoadGraphError.duplicateRoad("A")) { try RoadGraph(sections: [s]) }
    }

    @Test func startPoseAndLengthComeFromRouteData() throws {
        let graph = try RoadGraph(sections: [SyntheticRoute.section()])
        #expect(graph.startPose == Pose(position: .zero, yaw: 0))
        #expect(graph.routeLengthMetres == 1100)
        #expect(graph.cameras.map(\.id) == ["cam1"])
    }

    @Test func minimalFixtureFileLoads() throws {
        let graph = try RoadGraph(routeFile: Fixtures.minimalRouteData)
        #expect(graph.startPose.position == Vec3(1.8, 0, -5))
        #expect(graph.routeLengthMetres == 1185)
        #expect(graph.lanes(of: "t1s1_r0").map(\.kind) == [.general, .bus])
        #expect(graph.length(of: "t1s1_r0") == 1200)
    }

    @Test func chainedSectionsAddUpAndShiftByOriginOffset() throws {
        var second = SyntheticRoute.section(name: "syn2", offset: Vec3(1000, 0, 0))
        second.roads = second.roads.map { r in
            var r = r; r.id = RoadID(r.id.rawValue + "2"); return r
        }
        second.routePath.roads = ["A2", "B2"]
        second.junctions = []; second.signals = []
        let graph = try RoadGraph(sections: [SyntheticRoute.section(), second])
        #expect(graph.routeLengthMetres == 2200)
        #expect(graph.startPose.position == .zero)
        #expect(graph.routeOffset(of: "A2") == 1100)
        let pose = try #require(graph.pose(on: LaneRef(road: "A2", lane: 1), atDistance: 10))
        #expect(abs(pose.position.x - 1000) < 1e-9)
        let route = try #require(graph.routePosition(of: Vec3(1000, 0, -10)))
        #expect(abs(route.distanceAlongMetres - 1110) < 1e-6)
    }
}
