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
    route.junctions = []; route.barriers = []; route.structures = .empty; route.terrain = nil // format 2 extras of r1s1
    return RouteGeometry(route: route)
}

/// World-space centroids of every triangle of `kind`.
private func centroids(_ geo: RouteGeometry, _ kind: SurfaceKind) -> [Vec3] {
    var out: [Vec3] = []
    for (key, batches) in geo.sink.tiles {
        guard let b = batches[kind.slot] else { continue }
        let o = TileSink.origin(of: key)
        for t in stride(from: 0, to: b.indices.count, by: 3) {
            // Plain-colour kinds share one batch (T-100): pick this kind's triangles by their palette pixel.
            if let uv = kind.paletteUV, b.uvs[Int(b.indices[t])] != uv { continue }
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
    @Test("without its lane-drop tapers r1s1 builds the pinned mesh (T-043, re-pinned by T-077 for the exact trench ground and lane-add kerbs)")
    func roadsWithoutTaperGiveTheSameMesh() throws {
        var route = try loadRoute()
        #expect(route.roads.contains { $0.startTaper != nil }, "r1s1 should carry tapers on rt09 and rt15")
        for i in route.roads.indices { route.roads[i].startTaper = nil }
        let f = meshFingerprint(RouteGeometry(route: route))
        // Structural checks that do not depend on the pinned hash.
        #expect(f.vertices > 10_000 && f.vertices < 3_000_000, "vertices \(f.vertices)")
        #expect(f.indices > 0 && f.indices % 3 == 0, "indices \(f.indices)")
        #expect(f.vertices == 504_243, "vertices \(f.vertices)")
        #expect(String(f.hash, radix: 16) == "7e5bf4cf0738d0c2", "hash \(String(f.hash, radix: 16))")
    }

    @Test("r1s1 mesh is finite and has junction surfaces for the roundabout and side junctions (T-097b)")
    func r1s1MeshIsStructurallySound() throws {
        let route = try loadRoute()
        let geo = RouteGeometry(route: route)
        #expect(geo.clipper.surfaces.count > 50, "junction surfaces \(geo.clipper.surfaces.count)")
        #expect(route.junctions.contains { $0.surface != nil }, "format 2 junction polygons expected")
        var tris = 0
        for (_, batches) in geo.sink.tiles {
            for (_, b) in batches {
                tris += b.indices.count / 3
                #expect(b.indices.allSatisfy { Int($0) < b.positions.count })
                #expect(b.positions.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
                #expect(b.normals.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite })
            }
        }
        #expect(tris > 5_000 && tris < 1_500_000, "triangles \(tris)")
        #expect(!centroids(geo, .kerb).isEmpty)
    }

    @Test("the tapers add geometry only on the two drops")
    func taperChangesOnlyTheDrops() throws {
        let route = try loadRoute()
        var plain = route
        for i in plain.roads.indices { plain.roads[i].startTaper = nil }
        let withTaper = meshFingerprint(RouteGeometry(route: route)), without = meshFingerprint(RouteGeometry(route: plain))
        // Format 2: the wider taper start also clips more of the neighbouring road's verge and footway, so the count can
        // go either way; what matters is that the two differ and only locally.
        #expect(withTaper.vertices != without.vertices)
        #expect(abs(withTaper.vertices - without.vertices) < 2_000)
    }

    @Test("rendered kerbs and tarmac follow drivableEdges within 0.1 m on both r1s1 drops")
    func kerbsFollowDrivableEdges() throws {
        var route = try loadRoute()
        let drops = route.roads.filter { $0.startTaper != nil }
        #expect(drops.map(\.id.rawValue) == ["rt09", "rt15"])
        route.roads = drops; route.buildings = []; route.shopSlots = []; route.signs = []; route.cameras = []; route.props = []
        route.junctions = []; route.barriers = []; route.structures = .empty; route.terrain = nil
        let geo = RouteGeometry(route: route)
        for road in drops {
            let line = road.centreline.map { Vec2($0.x, $0.z) }
            var cum = [0.0]
            for i in 1..<line.count { cum.append(cum[i - 1] + simd_length(line[i] - line[i - 1])) }
            /// (distance along, signed lateral offset, right-positive) of a point from the plan centreline.
            func locate(_ p: Vec3) -> (Double, Double) {
                var best = (Double.infinity, 0.0, 0.0)
                for i in 0..<(line.count - 1) {
                    let d = line[i + 1] - line[i], len2 = simd_dot(d, d), q = Vec2(p.x, p.z) - line[i]
                    let t = min(max(simd_dot(q, d) / len2, 0), 1), off = q - d * t
                    let dist = simd_length(off)
                    if dist < best.0 { best = (dist, cum[i] + t * simd_length(d), simd_dot(off, Vec2(-d.y, d.x) / simd_length(d))) }
                }
                return (best.1, best.2)
            }
            let taper = try #require(road.startTaper)
            var inner = 0, tarmacChecked = 0
            for c in centroids(geo, .kerb) {
                let (d, lat) = locate(c)
                guard d > 1, d < taper.lengthMetres - 1 else { continue }
                let e = road.drivableEdges(atDistance: d)
                let edge = lat < 0 ? e.left : e.right, sign = lat < 0 ? -1.0 : 1.0
                // A kerb triangle starts at the drivable edge and stays inside the edge profile (kerb and footway bands in
                // format 2, else the 0.25 m M1 kerb): never on the tarmac, never beyond the bands.
                let off = (lat - edge) * sign
                let side = lat < 0 ? road.edges?.left : road.edges?.right
                let reach = side.map { $0.totalWidthMetres } ?? RouteGeometry.kerbWidth
                let near = off > -0.1 && off < reach + 0.1
                #expect(near, "\(road.id.rawValue) kerb at \(d) m is \(off) m beyond the drivable edge")
                if abs(off) < 0.1 { inner += 1 }
            }
            // Every tarmac corner sits on one of the two drivable edges (the quads are long, so check corners).
            for (key, batches) in geo.sink.tiles {
                guard let b = batches[.asphalt] else { continue }
                for position in b.positions {
                    let p = Vec3(position) + TileSink.origin(of: key)
                    let (d, lat) = locate(p)
                    guard abs(lat) < 15, d > -0.1 else { continue } // the other drop road's tarmac
                    let e = road.drivableEdges(atDistance: d)
                    let gap = min(abs(lat - e.left), abs(lat - e.right))
                    #expect(gap < 0.1, "\(road.id.rawValue) tarmac corner at \(d) m is \(gap) m off the edge")
                    if d < taper.lengthMetres - 1 { tarmacChecked += 1 }
                }
            }
            // Where the profile has a kerb band its inner faces sit on the drivable edge; the two drops have verges only
            // (rt09 a steel beam), so there the barrier must stand `offsetMetres` beyond the edge instead.
            let hasKerb = [road.edges?.left, road.edges?.right].contains { $0?.bands.contains { $0.kind == .kerb } == true }
            #expect(!hasKerb || inner > 20, "\(road.id.rawValue): inner kerb faces checked \(inner)")
            if let barrier = road.edges?.right.barrier, barrier.kind == .steelBeam {
                var checked = 0
                for c in centroids(geo, .steel) {
                    let (d, lat) = locate(c)
                    guard d > 1, d < taper.lengthMetres - 1, lat > 0 else { continue }
                    let off = lat - road.drivableEdges(atDistance: d).right
                    #expect(abs(off - barrier.offsetMetres) < 0.1, "\(road.id.rawValue) steel beam at \(d) m is \(off) m beyond the edge")
                    checked += 1
                }
                #expect(checked > 10, "\(road.id.rawValue): steel beam triangles checked \(checked)")
            }
            #expect(tarmacChecked >= 2)
        }
    }

    @Test("a lane drop's two ribbons share one mitred edge at both joints of r1s1")
    func dropJointsAreMitred() throws {
        let route = try loadRoute()
        let ribbons = RouteGeometry.joinedRibbons(route.roads)
        for (a, b) in [("rt08", "rt09"), ("rt14", "rt15")] {
            let ia = try #require(route.roads.firstIndex { $0.id.rawValue == a }), ib = try #require(route.roads.firstIndex { $0.id.rawValue == b })
            let ra = try #require(ribbons[ia]), rb = try #require(ribbons[ib])
            let last = ra.points.count - 1
            // No gap and no wedge: both outer edges meet, and the centre does too.
            #expect(simd_length(ra.edge(last, ra.leftOffset[last]) - rb.edge(0, rb.leftOffset[0])) < 1e-6, "\(a) left")
            #expect(simd_length(ra.edge(last, ra.rightOffset[last]) - rb.edge(0, rb.rightOffset[0])) < 1e-6, "\(a) right")
            #expect(simd_length(ra.points[last] - rb.points[0]) < 1e-6)
            #expect(rb.hasTaper)
            // The taper ends on a ribbon point, with the normal edges there.
            let end = try #require(route.roads[ib].startTaper).lengthMetres
            let k = try #require(rb.arc.firstIndex { abs($0 - end) < 0.2 })
            #expect(abs(rb.rightOffset[k] - route.roads[ib].laneWidthMetres / 2) < 0.01)
        }
    }

    @Test("no kerb lies on the drivable surface of another road on r1s1")
    func r1s1NothingOnSurface() throws {
        let route = try loadRoute()
        let geo = RouteGeometry(route: route)
        #expect(geo.clipper.surfaces.count > 50)
        // T-076: the step kerb sits just behind the wide road's mitred first edge (0.25 m deep), inside the round end cap
        // the clipper uses for a surface's start. Only a kerb in that band, behind the step line, is exempt for that road.
        let ribbons = RouteGeometry.joinedRibbons(route.roads)
        var steps: [Int: (origin: Vec3, fwd: Vec3)] = [:]
        for add in RouteGeometry.laneAdds(route.roads) {
            guard let r = ribbons[add.wide] else { continue }
            steps[add.wide] = (r.points[0], simd_normalize(Vec3(r.right[0].z, 0, -r.right[0].x)))
        }
        func underKerb(_ p: Vec3) -> Int {
            geo.clipper.surfaces.filter { s in
                guard JunctionClipper.onSurface(s, x: p.x, z: p.z, y: p.y, margin: 0.4) else { return false }
                guard let step = steps[s.owner] else { return true }
                let along = simd_dot(Vec3(p.x - step.origin.x, 0, p.z - step.origin.z), step.fwd)
                return !(along > -RouteGeometry.kerbWidth - 0.05 && along < 0.05)
            }.count
        }
        // A kerb sits beside its own road, so any surface under it belongs to another road.
        let kerbsOn = centroids(geo, .kerb).filter { underKerb($0) >= 1 }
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
        // 938,769 on the v2 map (T-097b; was 445,621 on v1); the bound leaves headroom but would catch a return to whole-road scans.
        #expect(geo.clipper.segmentTests > 0)
        #expect(geo.clipper.segmentTests < 1_250_000, "segment tests: \(geo.clipper.segmentTests)")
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
