// Owner: gameplay-engineer (T-098). surface(at:), barrier(near:) and junction polygons (RoadNetwork v2).
import Testing
import CoreContracts
@testable import RoadNetwork

@Suite struct RoadSurfaceTests {
    let graph: RoadGraph
    init() throws { graph = try RoadGraph(sections: [SyntheticRoute.sectionV2()]) }

    func kind(_ x: Double, _ z: Double = -100, y: Double = 0) -> RoadSurfaceKind? { graph.surface(at: Vec3(x, y, z))?.kind }

    @Test func lanesAreAsphaltWithTheRoadAndHeight() throws {
        let s = try #require(graph.surface(at: Vec3(3.65, 0, -100)))
        #expect(s.kind == .asphalt && s.road == "A" && s.height == 0 && s.normal == Vec3(0, 1, 0))
    }

    @Test func laneDividersAndEdgeLinesArePaintedLines() {
        #expect(kind(-5.475 + 3.65) == .line)       // between lane 0 and lane 1
        #expect(kind(-5.46) == .line)               // left edge line
        #expect(kind(5.46) == .line)                // right edge line
        #expect(kind(-3.0) == .asphalt)
    }

    @Test func bandsBeyondTheLanesAreReadOutwardInOrder() throws {
        #expect(kind(5.475 + 1.0) == .hardShoulder)
        let kerb = try #require(graph.surface(at: Vec3(5.475 + 2.5 + 0.05, 0, -100)))
        #expect(kerb.kind == .kerb && abs(kerb.height - SyntheticRoute.kerbHeight) < 1e-9)
        #expect(kind(8.3) == .verge)
        #expect(kind(-5.475 - 1) == .verge)
        #expect(kind(-5.475 - 2.5) == nil)    // past the last band: the road data says nothing
    }

    @Test func aRoadWithoutEdgesCoversOnlyItsLanes() {
        #expect(kind(300, -499) == .asphalt)
        #expect(kind(300, -500 + 4) == nil)         // 4 m beside the 2 x 3.5 m road B lanes (half width 3.5)
    }

    @Test func heightPicksTheLevelWhereRoadsStack() {
        #expect(kind(0, -100, y: 8) == nil)
        #expect(kind(0, -100, y: 1.5) == .asphalt)
    }

    @Test func pastTheRoadEndThereIsNothing() {
        #expect(kind(0, 10) == nil)
    }

    @Test func junctionPolygonIsAsphaltWithIslands() throws {
        let plain = try #require(graph.surface(at: Vec3(105, 0, -270)))
        #expect(plain.kind == .asphalt && plain.road == nil)
        let raised = try #require(graph.surface(at: Vec3(115, 0, -285)))
        #expect(raised.kind == .kerb && abs(raised.height - SyntheticRoute.kerbHeight) < 1e-9)
        let painted = try #require(graph.surface(at: Vec3(130, 0, -285)))
        #expect(painted.kind == .line && painted.height == 0)
        #expect(graph.junction(at: Vec3(105, 0, -270)) == "jn2")
        #expect(graph.junction(at: Vec3(150, 0, -270)) == nil)
        #expect(graph.junction(at: Vec3(105, 9, -270)) == nil)
    }

    @Test func nearestBarrierHasKindHeightAndAFacingNormal() throws {
        // Steel beam 8 m outside the right lane edge: x = 13.475, running along z.
        let hit = try #require(graph.barrier(near: Vec3(12, 0, -100), maxDistance: 3))
        #expect(hit.kind == .steelBeam && hit.heightMetres == 0.8)
        #expect(abs(hit.distance - 1.475) < 1e-9 && abs(hit.point.x - 13.475) < 1e-9)
        #expect(hit.normal == Vec2(-1, 0))                        // faces the car side
        let behind = try #require(graph.barrier(near: Vec3(15, 0, -100), maxDistance: 3))
        #expect(behind.normal == Vec2(1, 0))
        #expect(graph.barrier(near: Vec3(5, 0, -100), maxDistance: 3) == nil)
    }

    @Test func barrierDataAndWallsAreBarriers() throws {
        #expect(try #require(graph.barrier(near: Vec3(301, 0, -150), maxDistance: 2)).kind == .concreteStep)
        let wall = try #require(graph.barrier(near: Vec3(420, 0, -98), maxDistance: 3))
        #expect(wall.kind == .wall && wall.heightMetres == 5)
        #expect(graph.barrier(near: Vec3(301, 8, -150), maxDistance: 2) == nil)   // another level
    }

    @Test func aRaisedIslandIsAnIslandBarrierAndAPaintedOneIsNot() throws {
        let hit = try #require(graph.barrier(near: Vec3(108, 0, -285), maxDistance: 3))
        #expect(hit.kind == .island && abs(hit.heightMetres - SyntheticRoute.kerbHeight) < 1e-9)
        #expect(hit.normal == Vec2(-1, 0))                        // out of the island, towards the car on the outside
        #expect(graph.barrier(near: Vec3(122.5, 0, -285), maxDistance: 1.4) == nil)   // beside the painted island: nothing within reach
        #expect(graph.barrier(near: Vec3(133, 0, -285), maxDistance: 1) == nil)
    }

    @Test func roadsAreStillRoutedThroughJunctionLinks() {
        // Lane successors across a junction are unchanged by format 2 data.
        #expect(graph.successors(of: LaneRef(road: "A", lane: 2)) == [LaneRef(road: "B", lane: 1)])
    }
}
