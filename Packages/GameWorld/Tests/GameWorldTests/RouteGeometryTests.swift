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

    @Test("the route start has asphalt and tunnel tiles keep ground except over the cut")
    func asphaltAtStart() throws {
        let route = try loadR1S1()
        let geo = RouteGeometry(route: route)
        let key = TileSink.key(for: route.routePath.start.position)
        #expect(geo.sink.tiles[key]?[.asphalt]?.isEmpty == false)
        let tunnel = try #require(route.roads.first { $0.structure == .tunnel })
        let tk = TileSink.key(for: tunnel.centreline[0])
        #expect(geo.sink.tiles[tk]?[.ground]?.isEmpty == false)
        let mid = tunnel.centreline[1]
        #expect(!groundCovers(geo, x: mid.x, z: mid.z))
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


// MARK: Phase 2 geometry rules

/// True if any ground triangle contains the plan point (world coordinates).
func groundCovers(_ geo: RouteGeometry, x: Double, z: Double) -> Bool {
    let key = TileSink.key(for: Vec3(x, 0, z))
    let o = TileSink.origin(of: key)
    guard let ground = geo.sink.tiles[key]?[.ground] else { return false }
    let p = SIMD2<Float>(Float(x - o.x), Float(z - o.z))
    for t in stride(from: 0, to: ground.indices.count, by: 3) {
        let a = ground.positions[Int(ground.indices[t])], b = ground.positions[Int(ground.indices[t + 1])], c = ground.positions[Int(ground.indices[t + 2])]
        func side(_ p1: SIMD2<Float>, _ p2: SIMD2<Float>, _ p3: SIMD2<Float>) -> Float { (p1.x - p3.x) * (p2.y - p3.y) - (p2.x - p3.x) * (p1.y - p3.y) }
        let a2 = SIMD2(a.x, a.z), b2 = SIMD2(b.x, b.z), c2 = SIMD2(c.x, c.z)
        let d1 = side(p, a2, b2), d2 = side(p, b2, c2), d3 = side(p, c2, a2)
        if !((d1 < 0 || d2 < 0 || d3 < 0) && (d1 > 0 || d2 > 0 || d3 > 0)) { return true }
    }
    return false
}

private func syntheticRoute(road: RoadData, buildings: [BuildingData] = []) throws -> RouteSectionData {
    var route = try loadR1S1()
    route.roads = [road]
    route.buildings = buildings
    route.shopSlots = []; route.signs = []; route.cameras = []; route.props = []
    route.junctions = []; route.barriers = []; route.structures = .empty; route.terrain = nil // format 2 extras of r1s1
    return route
}

private func road(id: String, _ structure: RoadData.Structure, _ line: [Vec3], role: RoadRole = .route) -> RoadData {
    RoadData(id: RoadID(id), roadClass: .primary, role: role, ref: nil, centreline: line,
             lanes: [LaneData(kind: .general, widthMetres: 3.65, busHours: nil, rightLine: "dashed"),
                     LaneData(kind: .general, widthMetres: 3.65, busHours: nil, rightLine: "solid")],
             speedLimits: [], drivableLengthMetres: nil, blockKind: nil, isBusRoute: false, structure: structure,
             kerbs: .init(left: true, right: true), source: [])
}

@Suite struct TunnelGroundTests {
    @Test("a tunnel leaves the ground open over the road and covered 30 m away, with walls and a floor")
    func trench() throws {
        let line = [Vec3(100, 0, 0), Vec3(100, -7, -100), Vec3(100, -7, -200), Vec3(100, 0, -300)]
        let geo = RouteGeometry(route: try syntheticRoute(road: road(id: "t", .tunnel, line)))
        #expect(!groundCovers(geo, x: 100, z: -150))
        #expect(!groundCovers(geo, x: 103, z: -150))
        #expect(groundCovers(geo, x: 130, z: -150))
        #expect(groundCovers(geo, x: 100, z: -350))
        let concrete = try #require(geo.sink.tiles.values.compactMap { $0[.concrete] }.first)
        #expect(!concrete.isEmpty)
    }

    @Test("an underpass is cut the same way")
    func underpass() throws {
        let line = [Vec3(50, -7, -20), Vec3(50, -9, -60)]
        let geo = RouteGeometry(route: try syntheticRoute(road: road(id: "u", .underpass, line)))
        #expect(!groundCovers(geo, x: 50, z: -40))
        #expect(groundCovers(geo, x: 90, z: -40))
    }

    @Test("ground-level roads keep the whole tile covered")
    func openGround() throws {
        let geo = RouteGeometry(route: try syntheticRoute(road: road(id: "g", .ground, [Vec3(100, 0, 0), Vec3(100, 0, -100)])))
        #expect(groundCovers(geo, x: 100, z: -50))
    }
}

@Suite struct RoadSurfaceTests {
    @Test("lane lines sit above their road surface and side roads sit below the route")
    func zFightMargins() throws {
        let route = try syntheticRoute(road: road(id: "r", .ground, [Vec3(100, 0, 0), Vec3(100, 0, -100)]))
        let geo = RouteGeometry(route: route)
        let batches = try #require(geo.sink.tiles.values.first)
        let asphaltTop = try #require(batches[.asphalt]?.positions.map(\.y).max())
        let lineY = try #require(batches[.paint]?.positions.map(\.y).min())
        #expect(Double(lineY - asphaltTop) >= RouteGeometry.lineLift - 1e-4)
        let side = RouteGeometry.surfaceLift(road(id: "s", .ground, [], role: .sideRoad))
        let junction = RouteGeometry.surfaceLift(road(id: "j", .ground, [], role: .junction))
        #expect(side < junction && junction < RouteGeometry.surfaceLift(road(id: "m", .ground, [])))
        #expect(RouteGeometry.surfaceLift(road(id: "b", .bridge, [], role: .sideRoad)) == 0)
    }

    @Test("bridge parapets face away from the deck on both sides")
    func parapetFaces() throws {
        let geo = RouteGeometry(route: try syntheticRoute(road: road(id: "b", .bridge, [Vec3(100, 6, 0), Vec3(100, 7, -100)])))
        let o = TileSink.origin(of: TileSink.key(for: Vec3(100, 0, -50)))
        let concrete = try #require(geo.sink.tiles[TileSink.key(for: Vec3(100, 0, -50))]?[.concrete])
        // Outer parapet face sits 0.2 m outside the deck edge (3.65 m from the centre line).
        var outward = 0, inward = 0
        for (p, n) in zip(concrete.positions, concrete.normals) where abs(abs(Double(p.x) + o.x - 100) - 3.85) < 0.01 && abs(n.x) > 0.9 {
            if (Double(p.x) + o.x - 100) * Double(n.x) > 0 { outward += 1 } else { inward += 1 }
        }
        #expect(outward > 0)
        #expect(inward == 0)
    }

    @Test("duplicate building ids do not trap and keep the first")
    func duplicateBuildingIDs() throws {
        let fp: [Vec2] = [[100, 100], [110, 100], [110, 110], [100, 110]]
        func b(_ h: Double) -> BuildingData {
            BuildingData(id: BuildingID("dup"), footprint: fp, baseHeight: 0, heightMetres: h, roof: "flat", facade: "brick", shopSlot: nil, source: [])
        }
        var route = try syntheticRoute(road: road(id: "g", .ground, [Vec3(100, 0, 0), Vec3(100, 0, -100)]), buildings: [b(8), b(12)])
        route.shopSlots = [ShopSlotData(id: ShopSlotID("s"), spinOff: SpinOffID("x"), category: "pub",
                                        frontage: LineSegment(a: [100, 0, 100], b: [110, 0, 100]), building: BuildingID("dup"))]
        let geo = RouteGeometry(route: route)
        #expect(geo.counts.buildings == 2)
        #expect(geo.counts.fascias == 1)
    }
}

@Suite struct PlacementTests {
    @Test("r1s1 signs and cameras become model placements; vans are only candidates until the run picks them")
    func r1s1Placements() throws {
        let route = try loadR1S1()
        let geo = RouteGeometry(route: route)
        let signs = geo.placements.filter { $0.kind == .sign }
        let fixed = geo.placements.filter { $0.kind == .fixedCamera }
        let vans = geo.placements.filter { $0.kind == .mobileVan }
        #expect(signs.count == route.signs.count)
        #expect(fixed.count == route.cameras.filter { $0.type != .mobileVan }.count)
        #expect(vans.count == route.cameras.filter { $0.type == .mobileVan }.count)
        #expect(Set(geo.placements.map(\.asset)).isSubset(of: Set(SceneModels.propAssets)))
    }

    @Test("a camera faces back down its road: travel yaw plus 180 degrees")
    func cameraYaw() {
        let r = road(id: "n", .ground, [Vec3(0, 0, 0), Vec3(0, 0, -100)])   // travel north: yaw 0
        #expect(abs(RouteGeometry.roadYaw(near: Vec3(5, 0, -50), road: r)) < 1e-9)
        let west = road(id: "w", .ground, [Vec3(0, 0, 0), Vec3(-100, 0, 0)])  // travel west: yaw +90 degrees
        #expect(abs(RouteGeometry.roadYaw(near: Vec3(-50, 0, 5), road: west) - .pi / 2) < 1e-9)
    }
}
