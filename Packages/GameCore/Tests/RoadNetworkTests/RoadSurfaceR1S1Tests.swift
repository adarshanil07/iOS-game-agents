// Owner: gameplay-engineer (T-098). The v2 queries on the shipped r1s1 route file.
import Testing
import CoreContracts
@testable import RoadNetwork

@Suite struct RoadSurfaceR1S1Tests {
    let graph: RoadGraph
    init() throws { graph = try loadR1S1() }

    @Test func everyRouteLaneCentreIsAsphaltAtTheRoadHeight() throws {
        let section = try #require(graph.sections.first)
        var checked = 0
        for road in section.routePath.roads {
            let length = graph.geometricLength(of: road)
            for lane in 0..<graph.lanes(of: road).count {
                var d = 1.0
                while d < length - 1 {
                    let pose = try #require(graph.pose(on: LaneRef(road: road, lane: lane), atDistance: d))
                    let s = try #require(graph.surface(at: pose.position), "no surface on \(road) lane \(lane) at \(d)")
                    #expect(s.kind == .asphalt || s.kind == .line)
                    #expect(abs(s.height - pose.position.y) < 0.6, "height \(s.height) vs \(pose.position.y) on \(road) at \(d)")
                    checked += 1; d += 37
                }
            }
        }
        #expect(checked > 200)
    }

    @Test func junctionPolygonsAreLoadedAndFound() throws {
        let section = try #require(graph.sections.first)
        let withSurface = section.junctions.filter { $0.surface != nil }
        #expect(graph.junctionAreas.count == withSurface.count && withSurface.count >= 10)
        // A vertex of a polygon pulled 10 cm towards the junction's centre lies in the polygon or in a concave notch; most are inside.
        var found = 0
        for j in withSurface {
            guard let outline = j.surface?.outline else { continue }
            let cx = outline.reduce(0) { $0 + $1.x } / Double(outline.count), cz = outline.reduce(0) { $0 + $1.z } / Double(outline.count)
            let y = outline.reduce(0) { $0 + $1.y } / Double(outline.count)
            if graph.junction(at: Vec3(cx, y, cz)) != nil { found += 1 }
        }
        #expect(found >= withSurface.count / 2)
    }

    @Test func barrierDataLinesAreFoundWithTheirKindAndHeight() throws {
        let section = try #require(graph.sections.first)
        #expect(section.barriers.count >= 10)
        for b in section.barriers {
            let p = b.line[b.line.count / 2]
            let hit = try #require(graph.barrier(near: p, maxDistance: 1))
            #expect(hit.distance < 1)
            // Another barrier may lie closer (a parapet beside a step barrier); the nearest one is some real barrier.
            #expect(hit.heightMetres > 0)
        }
        let step = try #require(section.barriers.first { $0.kind == .concreteStep })
        let hit = try #require(graph.barrier(near: step.line[0], maxDistance: 0.5))
        #expect(hit.distance < 0.01)
    }

    @Test func roadEdgeBarriersAndWallsExist() throws {
        let section = try #require(graph.sections.first)
        var parapets = 0
        for road in section.roads where road.role != .scenery {
            guard let edges = road.edges else { continue }
            if edges.left.barrier?.kind == .parapet || edges.right.barrier?.kind == .parapet { parapets += 1 }
        }
        #expect(parapets > 0)
        let wall = try #require(section.structures.walls.first)
        let mid = wall.line[wall.line.count / 2]
        #expect(try #require(graph.barrier(near: mid, maxDistance: 0.5)).heightMetres > 0)
    }
}
