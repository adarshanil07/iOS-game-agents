// Owner: map-data task (gameplay-engineer). Small plan-view geometry helpers for the builder.
import CoreContracts
import Foundation

/// Rounds to 1 cm (ARCHITECTURE §7.2) and removes negative zero so output bytes are stable.
func q(_ x: Double) -> Double { (x * 100).rounded() / 100 + 0.0 }
func q(_ v: Vec3) -> Vec3 { Vec3(q(v.x), q(v.y), q(v.z)) }
func q(_ v: Vec2) -> Vec2 { Vec2(q(v.x), q(v.y)) }

func length(_ v: Vec2) -> Double { (v.x * v.x + v.y * v.y).squareRoot() }
func dist(_ a: Vec2, _ b: Vec2) -> Double { length(a - b) }

/// Yaw per the Geometry.swift convention: forward = (-sin yaw, 0, -cos yaw).
func yaw(from d: Vec2) -> Double { atan2(-d.x, -d.y) }

/// A polyline in plan view with cumulative distances. Heights are carried alongside.
struct Polyline: Sendable {
    var pts: [Vec3]
    var cum: [Double]
    var total: Double { cum.last ?? 0 }

    init(_ pts: [Vec3]) {
        self.pts = pts
        var c = [0.0]
        for i in 1..<max(pts.count, 1) { c.append(c[i - 1] + dist(Plan.xz(pts[i]), Plan.xz(pts[i - 1]))) }
        cum = pts.isEmpty ? [] : c
    }

    /// Position, unit direction (plan) at a distance along the line (clamped).
    func sample(_ s: Double) -> (pos: Vec3, dir: Vec2) {
        let d = min(max(s, 0), total)
        var i = 1
        while i < pts.count - 1 && cum[i] < d { i += 1 }
        let a = pts[i - 1], b = pts[i]
        let seg = max(cum[i] - cum[i - 1], 1e-9)
        let t = (d - cum[i - 1]) / seg
        let dir = Plan.xz(b - a)
        let l = max(length(dir), 1e-9)
        return (a + (b - a) * t, dir / l)
    }

    /// Closest point to `p` (plan): distance along, distance from, point.
    func project(_ p: Vec2) -> (along: Double, offset: Double, pos: Vec3) {
        var best = (along: 0.0, offset: Double.infinity, pos: pts[0])
        for i in 1..<pts.count {
            let a = Plan.xz(pts[i - 1]), b = Plan.xz(pts[i])
            let ab = b - a
            let l2 = max(ab.x * ab.x + ab.y * ab.y, 1e-12)
            let t = min(max(((p - a).x * ab.x + (p - a).y * ab.y) / l2, 0), 1)
            let c = a + ab * t
            let off = dist(p, c)
            if off < best.offset {
                best = (cum[i - 1] + t * (cum[i] - cum[i - 1]), off, pts[i - 1] + (pts[i] - pts[i - 1]) * t)
            }
        }
        return best
    }

    /// The part of the line between two distances (both clamped).
    func slice(from s0: Double, to s1: Double) -> [Vec3] {
        let a = min(max(s0, 0), total), b = min(max(s1, 0), total)
        guard b > a else { return [sample(a).pos] }
        var out = [sample(a).pos]
        for i in 0..<pts.count where cum[i] > a + 1e-6 && cum[i] < b - 1e-6 { out.append(pts[i]) }
        out.append(sample(b).pos)
        return out
    }
}

/// Spatial hash of sample points along lines, for "is this within R metres of the route" questions.
struct PointGrid: Sendable {
    let cell: Double
    private var cells: [Int64: [Vec2]] = [:]

    init(cell: Double) { self.cell = cell }

    private func key(_ x: Int, _ y: Int) -> Int64 { (Int64(x) << 32) ^ Int64(UInt32(truncatingIfNeeded: y)) }

    mutating func add(line: Polyline, spacing: Double = 10) {
        var s = 0.0
        while s <= line.total {
            insert(Plan.xz(line.sample(s).pos))
            s += spacing
        }
        insert(Plan.xz(line.pts[line.pts.count - 1]))
    }

    mutating func insert(_ p: Vec2) {
        cells[key(Int((p.x / cell).rounded(.down)), Int((p.y / cell).rounded(.down))), default: []].append(p)
    }

    /// Smallest distance to any stored point within `radius` (nil if none).
    func nearest(to p: Vec2, within radius: Double) -> Double? { nearestPoint(to: p, within: radius).map { dist(p, $0) } }

    /// The stored point nearest to `p` within `radius` (nil if none).
    func nearestPoint(to p: Vec2, within radius: Double) -> Vec2? {
        let cx = Int((p.x / cell).rounded(.down)), cy = Int((p.y / cell).rounded(.down))
        let reach = Int((radius / cell).rounded(.up))
        var best: (d: Double, p: Vec2)?
        for x in (cx - reach)...(cx + reach) {
            for y in (cy - reach)...(cy + reach) {
                for c in cells[key(x, y)] ?? [] {
                    let d = dist(p, c)
                    if d <= radius, d < (best?.d ?? .infinity) { best = (d, c) }
                }
            }
        }
        return best?.p
    }
}

/// Signed area in plan with north up (x east, north = -z): positive = counter-clockwise from above.
func areaNorthUp(_ pts: [Vec2]) -> Double {
    var a = 0.0
    for i in 0..<pts.count {
        let p = pts[i], r = pts[(i + 1) % pts.count]
        a += p.x * (-r.y) - r.x * (-p.y)
    }
    return a / 2
}

func contains(_ poly: [Vec2], _ p: Vec2) -> Bool {
    var inside = false
    var j = poly.count - 1
    for i in 0..<poly.count {
        let a = poly[i], b = poly[j]
        if (a.y > p.y) != (b.y > p.y), p.x < (b.x - a.x) * (p.y - a.y) / (b.y - a.y) + a.x { inside.toggle() }
        j = i
    }
    return inside
}
