// Owner: gameplay-engineer. Triangulates the format 2 junction polygons (with island holes) into asphalt (T-100).
import CoreContracts
import simd

/// Ear clipping for a polygon with holes: each hole is joined to the outer ring by a bridge (two coincident edges).
enum HoleTriangulator {
    /// Triangles as triples of positions (plan x, z in `.x`, `.y`; height from the Vec3s).
    static func triangles(outer: [Vec3], holes: [[Vec3]]) -> [(Vec3, Vec3, Vec3)] { triangulate(outer: outer, holes: holes).triangles }

    /// As `triangles`, and the number of holes that found no clear bridge (left unbridged, so the ring is not cut there).
    static func triangulate(outer: [Vec3], holes: [[Vec3]]) -> (triangles: [(Vec3, Vec3, Vec3)], unbridged: Int) {
        func plan(_ p: Vec3) -> Vec2 { Vec2(p.x, p.z) }
        var ring = outer
        if PolygonTriangulator.signedArea(ring.map(plan)) < 0 { ring.reverse() }
        // Holes go in order of their rightmost vertex, farthest first, so each bridge stays outside the later ones.
        let ordered = holes.map { h in PolygonTriangulator.signedArea(h.map(plan)) > 0 ? Array(h.reversed()) : h }
            .sorted { ($0.map(\.x).max() ?? 0) > ($1.map(\.x).max() ?? 0) }
        var placed: [[Vec3]] = []
        var unbridged = 0
        for hole in ordered where hole.count >= 3 {
            guard let (ri, hi) = bridge(ring: ring, hole: hole, others: placed) else { unbridged += 1; continue }
            let rotated = Array(hole[hi...] + hole[..<hi])
            ring = Array(ring[...ri]) + rotated + [rotated[0], ring[ri]] + Array(ring[(ri + 1)...])
            placed.append(hole)
        }
        let flat = ring.map(plan)
        let idx = PolygonTriangulator.triangulate(flat)
        let tris = stride(from: 0, to: idx.count, by: 3).map { (ring[idx[$0]], ring[idx[$0 + 1]], ring[idx[$0 + 2]]) }
        return (tris, unbridged)
    }

    /// The closest (ring vertex, hole vertex) pair whose joining segment crosses no ring or hole edge.
    private static func bridge(ring: [Vec3], hole: [Vec3], others: [[Vec3]]) -> (Int, Int)? {
        func plan(_ p: Vec3) -> Vec2 { Vec2(p.x, p.z) }
        var pairs: [(Double, Int, Int)] = []
        for (hi, h) in hole.enumerated() { for (ri, r) in ring.enumerated() { pairs.append((simd_distance_squared(plan(h), plan(r)), ri, hi)) } }
        pairs.sort { $0.0 < $1.0 }
        for (_, ri, hi) in pairs.prefix(200) {
            let a = plan(ring[ri]), b = plan(hole[hi])
            var clear = true
            func test(_ poly: [Vec3]) {
                for k in 0..<poly.count where clear {
                    let p = plan(poly[k]), q = plan(poly[(k + 1) % poly.count])
                    if p == a || q == a || p == b || q == b { continue }
                    if crosses(a, b, p, q) { clear = false }
                }
            }
            test(ring); test(hole)
            for o in others { test(o) }
            if clear { return (ri, hi) }
        }
        return nil
    }

    private static func crosses(_ a: Vec2, _ b: Vec2, _ p: Vec2, _ q: Vec2) -> Bool {
        func cross(_ o: Vec2, _ u: Vec2, _ v: Vec2) -> Double { (u.x - o.x) * (v.y - o.y) - (u.y - o.y) * (v.x - o.x) }
        return cross(a, b, p) * cross(a, b, q) < 0 && cross(p, q, a) * cross(p, q, b) < 0
    }
}

extension RouteGeometry {
    /// Junction surface drop below the carriageway height, so a road ribbon that runs over it always wins.
    static let junctionSurfaceDrop = 0.05
    static let islandKerbMinimum = 0.12

    mutating func addJunctionSurfaces(_ route: RouteSectionData) {
        for junction in route.junctions {
            guard let s = junction.surface else { continue }
            if Task.isCancelled { isComplete = false; return }
            let drop = Vec3(0, -Self.junctionSurfaceDrop, 0)
            let outline = s.outline.map { $0 + drop }
            let holes = s.islands.map { $0.outline.map { $0 + drop } }
            let result = HoleTriangulator.triangulate(outer: outline, holes: holes)
            for (a, b, c) in result.triangles { sink.triangle(.asphalt, a, b, c, facing: Self.up) }
            unbridgedIslands += result.unbridged
            addOutlineKerb(outline, height: s.kerbHeightMetres)
            for island in s.islands where island.raised { addRaisedIsland(island.outline.map { $0 + drop }, height: max(s.kerbHeightMetres, Self.islandKerbMinimum)) }
        }
    }

    /// Kerb round the outline except where a road's surface lies just inside it (a road mouth, or an edge that a
    /// road's own kerb band already covers).
    private mutating func addOutlineKerb(_ outline: [Vec3], height h: Double) {
        guard h > 0.01, outline.count >= 3 else { return }
        var ring = outline
        if PolygonTriangulator.signedArea(ring.map { Vec2($0.x, $0.z) }) < 0 { ring.reverse() }
        let w = Self.kerbWidth, maxPiece = 1.5
        for i in 0..<ring.count {
            let a = ring[i], b = ring[(i + 1) % ring.count]
            let d = Vec2(b.x - a.x, b.z - a.z)
            let len = simd_length(d)
            guard len > 0.05 else { continue }
            let u = d / len
            let inward = Vec3(-u.y, 0, u.x), outward = -inward
            let pieces = max(1, Int((len / maxPiece).rounded(.up)))
            for k in 0..<pieces {
                let p0 = a + (b - a) * (Double(k) / Double(pieces)), p1 = a + (b - a) * (Double(k + 1) / Double(pieces))
                let mid = (p0 + p1) / 2 + inward * 0.6
                if clipper.covers(x: mid.x, z: mid.z, y: mid.y, excluding: -1) { continue }
                // Also drop a piece that lies on a road along its own line (the outline is a 0.5 m raster, so it can run inside one).
                if [0, 0.25, 0.5, 0.75, 1].contains(where: { let q = p0 + (p1 - p0) * $0; return clipper.covers(x: q.x, z: q.z, y: q.y, excluding: -1, margin: 0.4) || clipper.covers(x: q.x + outward.x * w, z: q.z + outward.z * w, y: q.y, excluding: -1, margin: 0.4) }) { continue }
                let up = Vec3(0, h, 0)
                sink.quad(.kerb, p0 + up, p1 + up, p1 + up + outward * w, p0 + up + outward * w, facing: Self.up)
                sink.quad(.kerb, p0, p1, p1 + up, p0 + up, facing: inward)
                sink.quad(.kerb, p0 + outward * w, p1 + outward * w, p1 + outward * w + up, p0 + outward * w + up, facing: outward)
            }
        }
    }

    /// A kerbed island: grass top at kerb height inside, a kerb face all round.
    private mutating func addRaisedIsland(_ outline: [Vec3], height h: Double) {
        var ring = outline
        if PolygonTriangulator.signedArea(ring.map { Vec2($0.x, $0.z) }) < 0 { ring.reverse() }
        let up = Vec3(0, h, 0)
        for i in 0..<ring.count {
            let a = ring[i], b = ring[(i + 1) % ring.count]
            let d = Vec2(b.x - a.x, b.z - a.z)
            let len = simd_length(d)
            guard len > 0.02 else { continue }
            let outward = Vec3(d.y, 0, -d.x) // right of travel on a positive-area ring is away from the island
            let pieces = max(1, Int((len / 1.5).rounded(.up)))
            for k in 0..<pieces {
                let p0 = a + (b - a) * (Double(k) / Double(pieces)), p1 = a + (b - a) * (Double(k + 1) / Double(pieces))
                // The island edge is a 0.5 m raster: where it runs inside a ring road, that road's own kerb stands instead.
                if [0, 0.25, 0.5, 0.75, 1].contains(where: { let q = p0 + (p1 - p0) * $0; return clipper.covers(x: q.x, z: q.z, y: q.y, excluding: -1, margin: 0.4) }) { continue }
                sink.quad(.kerb, p0, p1, p1 + up, p0 + up, facing: outward)
            }
        }
        for (a, b, c) in HoleTriangulator.triangles(outer: ring.map { $0 + up }, holes: []) {
            sink.triangle(.ground, a, b, c, facing: Self.up)
        }
    }
}
