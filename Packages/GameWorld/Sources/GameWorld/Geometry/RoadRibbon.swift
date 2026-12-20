// Owner: gameplay-engineer.
import CoreContracts
import simd

/// A road centreline with a per-vertex "right" vector (mitred, clamped) so strips at any lateral offset join up.
struct RoadRibbon: Sendable {
    let points: [Vec3]
    let right: [Vec3]
    /// Distance from the road start to each point.
    let arc: [Double]
    /// Drivable edge offsets (left is negative) at each point, including any start taper. Empty when the ribbon was
    /// made without a width. A point sits at the end of the taper, so edges are straight between points.
    let leftOffset: [Double]
    let rightOffset: [Double]
    /// True when the edges are not the constant half width (the ribbon starts with a taper).
    let hasTaper: Bool

    /// `previous` / `next` are the travel directions of the roads that continue into / out of this one; the end
    /// vertices are mitred with them so chained roads (a roundabout ring) share one edge instead of squared-off ends.
    init?(centreline: [Vec3], previous: Vec2? = nil, next: Vec2? = nil, width: Double = 0, taper: StartTaper? = nil) {
        var pts: [Vec3] = []
        for p in centreline where pts.last.map({ simd_distance($0, p) > 0.05 }) ?? true { pts.append(p) }
        guard pts.count >= 2 else { return nil }
        if let taper { Self.insertTaperEnd(&pts, at: taper.lengthMetres) }
        var dirs: [Vec2] = []
        for i in 0..<(pts.count - 1) {
            let d = Vec2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z)
            dirs.append(simd_normalize(d))
        }
        var rights: [Vec3] = []
        for i in 0..<pts.count {
            var dPrev = dirs[max(i - 1, 0)], dNext = dirs[min(i, dirs.count - 1)]
            if i == 0, let previous { dPrev = previous }
            if i == pts.count - 1, let next { dNext = next }
            let d = dPrev + dNext
            let dn = simd_length(d) > 1e-6 ? simd_normalize(d) : dNext
            // Right of travel: forward (0,-1) in (x,z) maps to +X.
            var r = Vec3(-dn.y, 0, dn.x)
            let cosHalf = max(simd_dot(dn, dNext), 0.5)
            r /= cosHalf
            rights.append(r)
        }
        var arc: [Double] = [0]
        for i in 1..<pts.count { arc.append(arc[i - 1] + simd_distance(pts[i - 1], pts[i])) }
        self.points = pts; self.right = rights; self.arc = arc
        hasTaper = taper != nil && width > 0
        if width > 0 {
            var plan = 0.0, l: [Double] = [], r: [Double] = []
            for i in 0..<pts.count {
                if i > 0 { plan += simd_length(Vec2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z)) }
                let e = DrivableEdges(width: width, taper: taper, atDistance: plan)
                l.append(e.left); r.append(e.right)
            }
            leftOffset = l; rightOffset = r
        } else {
            leftOffset = []; rightOffset = []
        }
    }

    /// Adds a point where the plan distance from the start reaches `distance` (unless one is already within 0.05 m).
    private static func insertTaperEnd(_ pts: inout [Vec3], at distance: Double) {
        var cum = 0.0
        for i in 1..<pts.count {
            let seg = simd_length(Vec2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z))
            if distance > cum + 0.05 && distance < cum + seg - 0.05 {
                let t = (distance - cum) / seg
                pts.insert(pts[i - 1] + (pts[i] - pts[i - 1]) * t, at: i)
                return
            }
            cum += seg
        }
    }

    /// Unit direction of the first / last segment in plan.
    var startDirection: Vec2 { Vec2(points[1].x - points[0].x, points[1].z - points[0].z).normalizedOrZero }
    var endDirection: Vec2 {
        let n = points.count
        return Vec2(points[n - 1].x - points[n - 2].x, points[n - 1].z - points[n - 2].z).normalizedOrZero
    }

    var length: Double { arc.last ?? 0 }

    func edge(_ i: Int, _ offset: Double, lift: Double = 0) -> Vec3 {
        points[i] + right[i] * offset + Vec3(0, lift, 0)
    }

    /// Point at segment `i`, fraction `t`, lateral `offset`.
    func edge(_ i: Int, t: Double, _ offset: Double, lift: Double = 0) -> Vec3 {
        let a = edge(i, offset, lift: lift), b = edge(i + 1, offset, lift: lift)
        return a + (b - a) * t
    }
}

extension SIMD2 where Scalar == Double {
    var normalizedOrZero: Vec2 { let l = simd_length(self); return l > 1e-9 ? self / l : .zero }
}
