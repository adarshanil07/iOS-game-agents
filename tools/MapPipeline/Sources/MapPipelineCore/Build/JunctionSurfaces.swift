// Owner: map-data task (gameplay-engineer). T-097: junction polygons ("node polygons", T-092 §2). Road ribbons near a
// junction are stamped on a 0.5 m raster, closed with a kerb-radius disc, and traced into outlines with holes
// (the roundabout centre, splitter islands), so arms butt-join one surface instead of overlapping.
import CoreContracts
import Foundation

struct BuiltJunctionSurface: Sendable {
    var centre: Vec3
    var kind: JunctionData.Kind
    var surface: JunctionSurface
    var roads: [RoadID]
}

enum JunctionSurfaces {
    static let clusterJoinMetres = 45.0
    static let zoneMetres = 28.0          // road length kept either side of a junction point
    static let levelToleranceMetres = 2.5 // a road 3 m or more above or below belongs to another level
    static let cellMetres = 0.5
    static let kerbRadiusMetres = 4.0
    static let minIslandAreaM2 = 4.0
    static let minSurfaceAreaM2 = 30.0
    static let simplifyMetres = 0.3
    static let kerbHeight = 0.12
    static let maxCells = 4_000_000

    static func halfWidth(_ r: RoadData) -> Double { r.lanes.reduce(0) { $0 + $1.widthMetres } / 2 + (r.edges?.left.pavedWidthMetres ?? 0) + 0.3 }

    static func build(roads: [RoadData], notes: inout [String]) -> [BuiltJunctionSurface] {
        // 1. Junction points: every side-road start, and a sample every 15 m along each ring.
        var pts: [(p: Vec3, ring: Bool)] = []
        for r in roads {
            if r.role == .sideRoad, let p = r.centreline.first { pts.append((p, false)) }
            if r.role == .junction {
                let line = Polyline(r.centreline)
                var s = 0.0
                while s <= line.total { pts.append((line.sample(s).pos, true)); s += 15 }
            }
        }
        // 2. Cluster by distance and level.
        var parent = Array(0..<pts.count)
        func find(_ i: Int) -> Int { var i = i; while parent[i] != i { parent[i] = parent[parent[i]]; i = parent[i] }; return i }
        var grid: [Int64: [Int]] = [:]
        func key(_ x: Int, _ z: Int) -> Int64 { (Int64(x) << 32) ^ Int64(UInt32(truncatingIfNeeded: z)) }
        for (i, p) in pts.enumerated() {
            let cx = Int((p.p.x / clusterJoinMetres).rounded(.down)), cz = Int((p.p.z / clusterJoinMetres).rounded(.down))
            for x in (cx - 1)...(cx + 1) {
                for z in (cz - 1)...(cz + 1) {
                    for j in grid[key(x, z)] ?? [] where abs(pts[j].p.y - p.p.y) < levelToleranceMetres
                        && dist(Plan.xz(p.p), Plan.xz(pts[j].p)) < clusterJoinMetres { parent[find(i)] = find(j) }
                }
            }
            grid[key(cx, cz), default: []].append(i)
        }
        var clusters: [Int: [Int]] = [:]
        for i in pts.indices { clusters[find(i), default: []].append(i) }
        // Larger clusters first, then by position, for stable ids.
        let ordered = clusters.values.map { $0.sorted() }.sorted { ($0.first ?? 0) < ($1.first ?? 0) }

        var out: [BuiltJunctionSurface] = []
        let drawable = roads.filter { $0.role != .scenery }
        for members in ordered {
            let cps = members.map { pts[$0] }
            let ys = cps.map(\.p.y).sorted()
            let cy = ys[ys.count / 2]
            let hasRing = cps.contains { $0.ring }
            var lo = Plan.xz(cps[0].p), hi = lo
            for c in cps { let p = Plan.xz(c.p); lo = Vec2(min(lo.x, p.x), min(lo.y, p.y)); hi = Vec2(max(hi.x, p.x), max(hi.y, p.y)) }
            var mask = Mask(min: lo, max: hi, cell: cellMetres, pad: zoneMetres + kerbRadiusMetres + 6)
            guard mask.cols * mask.rows <= maxCells else { notes.append("junction near \(Int(lo.x)),\(Int(lo.y)) too large to outline"); continue }
            var used: Set<RoadID> = []
            for r in drawable {
                let hw = halfWidth(r)
                let c = r.centreline
                guard c.count >= 2 else { continue }
                for k in 1..<c.count {
                    let a = c[k - 1], b = c[k]
                    let m = Vec2((a.x + b.x) / 2, (a.z + b.z) / 2)
                    guard abs((a.y + b.y) / 2 - cy) < levelToleranceMetres else { continue }
                    guard cps.contains(where: { dist(Plan.xz($0.p), m) < zoneMetres }) else { continue }
                    let d = Plan.xz(b - a)
                    let l = length(d)
                    guard l > 1e-6 else { continue }
                    let u = d / l, n = rightNormal(u)
                    let pa = Plan.xz(a) - u * 0.3, pb = Plan.xz(b) + u * 0.3
                    mask.stamp(quad: [pa + n * hw, pb + n * hw, pb - n * hw, pa - n * hw])
                    used.insert(r.id)
                }
            }
            mask.close(radius: kerbRadiusMetres)
            var loops = mask.loops().map { simplifyLoop($0, tolerance: simplifyMetres) }
            loops = loops.filter { $0.count >= 3 }
            guard !loops.isEmpty else { continue }
            let areas = loops.map(areaNorthUp)
            let outerSign: Double = (areas.enumerated().max { abs($0.element) < abs($1.element) }?.element ?? 1) >= 0 ? 1 : -1
            var outers: [[Vec2]] = [], holes: [[Vec2]] = []
            for (i, l) in loops.enumerated() {
                let a = areas[i]
                if a * outerSign > 0 {
                    if abs(a) >= minSurfaceAreaM2 { outers.append(a > 0 ? l : Array(l.reversed())) }
                } else if abs(a) >= minIslandAreaM2 {
                    holes.append(a < 0 ? l : Array(l.reversed()))
                }
            }
            for outer in outers {
                let inside = holes.filter { contains(outer, $0[0]) }
                let islands = inside.map { JunctionSurface.Island(outline: $0.map { q(Vec3($0.x, cy, $0.y)) }, raised: true) }
                guard let surface = JunctionSurface(outline: outer.map { q(Vec3($0.x, cy, $0.y)) }, islands: islands,
                                                    kerbHeightMetres: kerbHeight) else { continue }
                var cx = 0.0, cz = 0.0
                for p in outer { cx += p.x; cz += p.y }
                let centre = Vec3(cx / Double(outer.count), cy, cz / Double(outer.count))
                out.append(BuiltJunctionSurface(centre: q(centre), kind: hasRing ? .roundabout : .priority, surface: surface,
                                                roads: used.sorted()))
            }
        }
        return out
    }
}
