import CoreContracts
import simd
import Foundation
import Testing
@testable import GameWorld

private func loadR1S1() throws -> RouteSectionData {
    // Packages/GameWorld/Tests/GameWorldTests/<file> -> repo root is 5 levels up.
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return try TuningLoader(source: .directory(url.appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
}

@Suite struct PolygonTriangulatorTests {
    @Test("ear clipping covers a concave L-shape exactly")
    func concaveArea() {
        let l: [Vec2] = [[0, 0], [4, 0], [4, 1], [1, 1], [1, 4], [0, 4]]
        let t = PolygonTriangulator.triangulate(l)
        #expect(t.count == 12)
        var area = 0.0
        for i in stride(from: 0, to: t.count, by: 3) {
            area += abs(PolygonTriangulator.signedArea([l[t[i]], l[t[i + 1]], l[t[i + 2]]]))
        }
        #expect(abs(area - 7) < 1e-9)
    }

    @Test("clockwise and closed rings triangulate too")
    func cwClosed() {
        let sq: [Vec2] = [[0, 0], [0, 2], [2, 2], [2, 0], [0, 0]]
        #expect(PolygonTriangulator.triangulate(sq).count == 6)
    }
}

@Suite struct MeshBatchTests {
    @Test("triangle winding is flipped to face the hint")
    func windingFollowsHint() {
        var b = MeshBatch()
        b.addTriangle([0, 0, 0], [1, 0, 0], [0, 0, 1], facing: [0, 1, 0])
        #expect(b.normals[0].y > 0.99)
        var c = MeshBatch()
        c.addTriangle([0, 0, 0], [1, 0, 0], [0, 0, 1], facing: [0, -1, 0])
        #expect(c.normals[0].y < -0.99)
    }

    @Test("degenerate triangles are dropped")
    func degenerate() {
        var b = MeshBatch()
        b.addTriangle([0, 0, 0], [1, 0, 0], [2, 0, 0], facing: [0, 1, 0])
        #expect(b.isEmpty)
    }

    @Test("a box has 5 faces (no bottom) = 10 triangles, all normals unit length")
    func box() {
        var s = TileSink()
        s.box(.pole, base: [10, 0, 10], size: [1, 2, 1], yaw: 0.7)
        #expect(s.totalTriangles == 10)
        let normals = s.tiles.values.flatMap { $0.values.flatMap(\.normals) }
        #expect(normals.allSatisfy { abs(simd_length($0) - 1) < 1e-4 })
    }
}

@Suite struct RouteGeometryTests {
    @Test("r1s1 builds every feature class and stays within the triangle budget")
    func r1s1Budget() throws {
        let route = try loadR1S1()
        let geo = RouteGeometry(route: route)
        #expect(geo.counts.roads == route.roads.count)
        #expect(geo.counts.buildings > 2000)
        #expect(geo.counts.fascias == route.shopSlots.count)
        #expect(geo.counts.piers > 0)
        // Whole-scene ceiling is generous; the per-view budget (500k) is checked in the preview perf report.
        #expect(geo.sink.totalTriangles < 2_000_000)
        let parts = geo.sink.tiles.values.reduce(0) { $0 + $1.count }
        #expect(parts > 20)
    }

    @Test("vertex positions are tile-relative so Float stays precise")
    func tileLocal() throws {
        let geo = RouteGeometry(route: try loadR1S1())
        let half = Float(TileSink.tileSize)
        for (_, batches) in geo.sink.tiles {
            for b in batches.values {
                // Features can overhang a tile edge (long road segments), but never by a kilometre.
                #expect(b.positions.allSatisfy { abs($0.x) < half * 3 && abs($0.z) < half * 3 })
            }
        }
    }

    @Test("the route start has asphalt and the ground tile hides under tunnels")
    func asphaltAtStart() throws {
        let route = try loadR1S1()
        let geo = RouteGeometry(route: route)
        let key = TileSink.key(for: route.routePath.start.position)
        #expect(geo.sink.tiles[key]?[.asphalt]?.isEmpty == false)
        let tunnel = try #require(route.roads.first { $0.structure == .tunnel })
        let tk = TileSink.key(for: tunnel.centreline[0])
        #expect(geo.sink.tiles[tk]?[.ground] == nil)
    }
}

@Suite struct RouteGeometryReport {
    @Test("prints scene totals for the perf report")
    func totals() throws {
        let t0 = Date()
        let geo = RouteGeometry(route: try loadR1S1())
        let ms = Date().timeIntervalSince(t0) * 1000
        let parts = geo.sink.tiles.values.reduce(0) { $0 + $1.count }
        print("GEOMETRY tiles=\(geo.sink.tiles.count) parts=\(parts) tris=\(geo.sink.totalTriangles) counts=\(geo.counts) buildMs=\(Int(ms))")
        #expect(geo.sink.tiles.count > 5)
    }
}
