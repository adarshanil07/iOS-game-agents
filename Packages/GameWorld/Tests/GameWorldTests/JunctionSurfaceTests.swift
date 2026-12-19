import CoreContracts
import Foundation
import simd
import Testing
@testable import GameWorld

private func loadRoute() throws -> RouteSectionData {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return try TuningLoader(source: .directory(url.appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
}

private func makeRoad(_ id: String, _ structure: RoadData.Structure, _ line: [Vec3], lanes: Int = 2) -> RoadData {
    RoadData(id: RoadID(id), roadClass: .primary, role: .route, ref: nil, centreline: line,
             lanes: (0..<lanes).map { LaneData(kind: .general, widthMetres: 3.65, busHours: nil, rightLine: $0 == lanes - 1 ? "solid" : "dashed") },
             speedLimits: [], drivableLengthMetres: nil, blockKind: nil, isBusRoute: false, structure: structure,
             kerbs: .init(left: true, right: true), source: [])
}

private func synthetic(_ roads: [RoadData]) throws -> RouteGeometry {
    var route = try loadRoute()
    route.roads = roads
    route.buildings = []; route.shopSlots = []; route.signs = []; route.cameras = []; route.props = []
    return RouteGeometry(route: route)
}

/// World-space centroids of every triangle of `kind`.
private func centroids(_ geo: RouteGeometry, _ kind: SurfaceKind) -> [Vec3] {
    var out: [Vec3] = []
    for (key, batches) in geo.sink.tiles {
        guard let b = batches[kind] else { continue }
        let o = TileSink.origin(of: key)
        for t in stride(from: 0, to: b.indices.count, by: 3) {
            let p = (0..<3).map { Vec3(b.positions[Int(b.indices[t + $0])]) }
            out.append((p[0] + p[1] + p[2]) / 3 + o)
        }
    }
    return out
}

private func surfaceCount(_ geo: RouteGeometry, _ p: Vec3, margin: Double) -> Int {
    geo.clipper.surfaces.filter { JunctionClipper.onSurface($0, x: p.x, z: p.z, y: p.y, margin: margin) }.count
}

/// Vertex count, index count and an order-independent hash of every tile mesh (positions, normals, uvs, indices).
private func meshFingerprint(_ geo: RouteGeometry) -> (vertices: Int, indices: Int, hash: UInt64) {
    var verts = 0, idx = 0, hash: UInt64 = 0
    func mix(_ h: inout UInt64, _ v: UInt64) { h = (h ^ v) &* 0x100000001b3 }
    for (key, batches) in geo.sink.tiles {
        for (kind, b) in batches {
            verts += b.positions.count; idx += b.indices.count
            var h: UInt64 = 0xcbf29ce484222325
            for c in "\(key.x),\(key.z),\(kind)".utf8 { mix(&h, UInt64(c)) }
            for p in b.positions { mix(&h, UInt64(p.x.bitPattern)); mix(&h, UInt64(p.y.bitPattern)); mix(&h, UInt64(p.z.bitPattern)) }
            for n in b.normals { mix(&h, UInt64(n.x.bitPattern)); mix(&h, UInt64(n.y.bitPattern)); mix(&h, UInt64(n.z.bitPattern)) }
            for u in b.uvs { mix(&h, UInt64(u.x.bitPattern)); mix(&h, UInt64(u.y.bitPattern)) }
            for i in b.indices { mix(&h, UInt64(i)) }
            hash &+= h // tiles and kinds come out of dictionaries in any order
        }
    }
    return (verts, idx, hash)
}

@Suite struct JunctionSurfaceTests {
    @Test("prints the r1s1 mesh fingerprint and geometry build time")
    func printsBuildMetrics() throws {
        let route = try loadRoute()
        var best = Double.infinity, geo = RouteGeometry(route: route)
        for _ in 0..<3 {
            let t = ContinuousClock().measure { geo = RouteGeometry(route: route) }
            best = min(best, Double(t.components.seconds) + Double(t.components.attoseconds) * 1e-18)
        }
        let f = meshFingerprint(geo)
        print("METRICS vertices=\(f.vertices) indices=\(f.indices) hash=\(String(f.hash, radix: 16)) build_s=\(best) segmentTests=\(geo.clipper.segmentTests)")
    }

    @Test("no kerb lies on the drivable surface of another road on r1s1")
    func r1s1NothingOnSurface() throws {
        let geo = RouteGeometry(route: try loadRoute())
        #expect(geo.clipper.surfaces.count > 50)
        // A kerb sits beside its own road, so any surface under it belongs to another road.
        let kerbsOn = centroids(geo, .kerb).filter { surfaceCount(geo, $0, margin: 0.4) >= 1 }
        #expect(kerbsOn.isEmpty, "kerb triangles on a road surface: \(kerbsOn.count)")
    }

    @Test("kerbs and lines remain along open road on r1s1")
    func r1s1KerbsRemain() throws {
        let geo = RouteGeometry(route: try loadRoute())
        #expect(centroids(geo, .kerb).count > 20_000)
        #expect(centroids(geo, .lineWhite).count > 3_000)
    }

    @Test("a crossing road clips the kerb in the middle only; the ends stay")
    func crossingClipsMiddle() throws {
        let main = makeRoad("m", .ground, (0...25).map { Vec3(0, 0, -4 * Double($0)) })
        let alone = try synthetic([main])
        let crossed = try synthetic([main, makeRoad("x", .ground, [Vec3(-50, 0, -50), Vec3(50, 0, -50)])])
        func mainKerbAtCrossing(_ p: Vec3) -> Bool { abs(abs(p.x) - 3.775) < 0.1 && abs(p.z + 50) < 2.5 }
        #expect(centroids(alone, .kerb).contains(where: mainKerbAtCrossing))
        // Nothing of the main road's kerb remains where the 7.3 m wide crossing road runs.
        #expect(!centroids(crossed, .kerb).contains(where: mainKerbAtCrossing))
        #expect(centroids(crossed, .kerb).contains { abs($0.x) < 4.2 && $0.z > -5 })
        #expect(centroids(crossed, .kerb).contains { abs($0.x) < 4.2 && $0.z < -95 })
    }

    @Test("where two roads cross, only one keeps its lane lines on the shared surface")
    func crossingLines() throws {
        let main = makeRoad("m", .ground, (0...25).map { Vec3(0, 0, -4 * Double($0)) })
        let cross = makeRoad("x", .ground, (0...25).map { Vec3(-50 + 4 * Double($0), 0, -50) })
        let geo = try synthetic([main, cross])
        func inBox(_ p: Vec3) -> Bool { abs(p.x) < 2.9 && abs(p.z + 50) < 3.2 }
        let shared = centroids(geo, .lineWhite).filter(inBox)
        let alone = centroids(try synthetic([main]), .lineWhite).filter(inBox)
        let crossAlone = centroids(try synthetic([cross]), .lineWhite).filter(inBox)
        #expect(!crossAlone.isEmpty)
        // Main's own lines stay; the crossing road's lines are dropped on the shared surface.
        #expect(shared.count == alone.count)
    }

    @Test("a flyover is not clipped by the road below and keeps its parapets; the road below keeps its kerbs")
    func flyoverIntact() throws {
        let ground = makeRoad("g", .ground, [Vec3(0, 0, 0), Vec3(0, 0, -100)])
        let deck = makeRoad("b", .bridge, [Vec3(-50, 6, -50), Vec3(50, 6, -50)])
        let both = try synthetic([ground, deck]), deckOnly = try synthetic([deck]), groundOnly = try synthetic([ground])
        #expect(centroids(both, .concrete).count == centroids(deckOnly, .concrete).count)
        #expect(centroids(both, .kerb).count == centroids(groundOnly, .kerb).count)
        #expect(centroids(both, .lineWhite).count == centroids(groundOnly, .lineWhite).count + centroids(deckOnly, .lineWhite).count)
    }

    @Test("chained roads share one mitred edge at their joint")
    func chainedJoint() throws {
        let a = makeRoad("a", .ground, [Vec3(0, 0, 0), Vec3(0, 0, -50)], lanes: 1)
        let b = makeRoad("b", .ground, [Vec3(0, 0, -50), Vec3(40, 0, -90)], lanes: 1)
        let ribbons = RouteGeometry.joinedRibbons([a, b])
        let ra = try #require(ribbons[0]), rb = try #require(ribbons[1])
        #expect(simd_length(ra.edge(1, 1.8) - rb.edge(0, 1.8)) < 1e-6)
        #expect(simd_length(ra.edge(1, -1.8) - rb.edge(0, -1.8)) < 1e-6)
        // Reversed twins are not joined.
        let twin = makeRoad("t", .ground, [Vec3(0, 0, -50), Vec3(0, 0, 0)], lanes: 1)
        #expect(RouteGeometry.joinedRibbons([a, twin])[0]?.right[1].x == 1)
    }

    @Test("two roads ending at one start: the first keeps it, the later one is not half-mitred")
    func chainingIsOneToOne() throws {
        let a1 = makeRoad("a1", .ground, [Vec3(0, 0, 0), Vec3(0, 0, -50)], lanes: 1)
        let a2 = makeRoad("a2", .ground, [Vec3(-30, 0, -20), Vec3(0, 0, -50)], lanes: 1)
        let b = makeRoad("b", .ground, [Vec3(0, 0, -50), Vec3(0, 0, -100)], lanes: 1)
        let ribbons = RouteGeometry.joinedRibbons([a1, a2, b])
        let r1 = try #require(ribbons[0]), r2 = try #require(ribbons[1]), rb = try #require(ribbons[2])
        #expect(simd_length(r1.edge(1, 1.8) - rb.edge(0, 1.8)) < 1e-6)
        // a2 lost the claim: it ends square on its own direction, exactly as if it stood alone.
        let alone = try #require(RoadRibbon(centreline: a2.centreline))
        #expect(simd_length(r2.edge(1, 1.8) - alone.edge(1, 1.8)) < 1e-9)
        #expect(simd_length(r2.edge(1, -1.8) - alone.edge(1, -1.8)) < 1e-9)
    }

    @Test("clipping r1s1 makes a bounded number of point-to-segment tests")
    func clippingWorkIsBounded() throws {
        let geo = RouteGeometry(route: try loadRoute())
        // 445,621 today; the bound leaves headroom but would catch a return to whole-road scans.
        #expect(geo.clipper.segmentTests > 0)
        #expect(geo.clipper.segmentTests < 600_000, "segment tests: \(geo.clipper.segmentTests)")
    }

    @Test("a strip far from every other road is accepted without any segment test")
    func farStripIsFree() throws {
        let main = makeRoad("m", .ground, (0...25).map { Vec3(0, 0, -4 * Double($0)) })
        let far = makeRoad("f", .ground, (0...25).map { Vec3(500, 0, -4 * Double($0)) })
        #expect(try synthetic([main, far]).clipper.segmentTests == 0)
    }

    @Test("Charlie Brown's ring roads are mitred into each other")
    func charlieBrownRing() throws {
        let route = try loadRoute()
        let ids = ["jr1305560995", "jr1305560997", "jr1305560996", "jr1305561000"]
        let idx = ids.compactMap { id in route.roads.firstIndex { $0.id.rawValue == id } }
        #expect(idx.count == 4)
        let ribbons = RouteGeometry.joinedRibbons(route.roads)
        var joined = 0
        for k in 0..<4 {
            guard let a = ribbons[idx[k]], let b = ribbons[idx[(k + 1) % 4]] else { continue }
            if simd_length(a.edge(a.points.count - 1, 1.8) - b.edge(0, 1.8)) < 1e-6 { joined += 1 }
        }
        #expect(joined == 4)
    }
}
