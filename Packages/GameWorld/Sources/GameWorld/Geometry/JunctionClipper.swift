// Owner: gameplay-engineer. Build-time helper: finds where one road's kerbs and lane lines lie on another road's surface.
import CoreContracts
import simd

/// The drivable surfaces of every low (non-flyover) road. A kerb or line piece that falls inside another road's
/// surface at about the same height is dropped, so junctions read as one continuous carriageway.
struct JunctionClipper: Sendable {
    struct Surface: Sendable {
        var owner: Int
        /// Lower wins a contested lane line (route before junction before side road, then data order).
        var priority: Int
        var points: [Vec3]
        var halfWidth: Double
        var minX: Double, maxX: Double, minZ: Double, maxZ: Double
    }

    /// Points on a surface closer than this to its edge still count as outside (adjoining roads just touch).
    static let edgeMargin = 0.15
    static let heightTolerance = 1.0
    static let sampleStep = 0.5

    private(set) var surfaces: [Surface] = []

    mutating func add(owner: Int, priority: Int, ribbon: RoadRibbon, halfWidth: Double) {
        let pad = halfWidth * 1.5 + 1
        let xs = ribbon.points.map(\.x), zs = ribbon.points.map(\.z)
        surfaces.append(Surface(owner: owner, priority: priority, points: ribbon.points, halfWidth: halfWidth,
                                minX: xs.min()! - pad, maxX: xs.max()! + pad, minZ: zs.min()! - pad, maxZ: zs.max()! + pad))
    }

    /// True if the plan point `(x, z)` at height `y` lies on a surface other than `owner`'s, `margin` inside its edge.
    func covers(x: Double, z: Double, y: Double, excluding owner: Int, beating priority: Int = .max, margin: Double = edgeMargin) -> Bool {
        for s in surfaces where s.owner != owner && s.priority < priority && x >= s.minX && x <= s.maxX && z >= s.minZ && z <= s.maxZ {
            if Self.onSurface(s, x: x, z: z, y: y, margin: margin) { return true }
        }
        return false
    }

    static func onSurface(_ s: Surface, x: Double, z: Double, y: Double, margin: Double) -> Bool {
        let p = Vec2(x, z)
        for i in 0..<(s.points.count - 1) {
            let a = s.points[i], b = s.points[i + 1]
            let a2 = Vec2(a.x, a.z), d = Vec2(b.x, b.z) - a2
            let len2 = simd_dot(d, d)
            let t = len2 > 1e-12 ? min(max(simd_dot(p - a2, d) / len2, 0), 1) : 0
            guard simd_length(p - (a2 + d * t)) < s.halfWidth - margin else { continue }
            if abs(a.y + (b.y - a.y) * t - y) < heightTolerance { return true }
        }
        return false
    }

    /// Sub-intervals of `[t0, t1]` along segment `i` of `ribbon` (strip centred at lateral `offset`) that stay off
    /// every other surface (for lines: every surface that outranks `priority`). Unaffected segments return the whole interval without sampling.
    func visibleRuns(owner: Int, priority: Int = .max, ribbon: RoadRibbon, segment i: Int, _ t0: Double, _ t1: Double, offset: Double) -> [(Double, Double)] {
        let a = ribbon.edge(i, offset), b = ribbon.edge(i + 1, offset)
        let lo = SIMD2(min(a.x, b.x) - 0.5, min(a.z, b.z) - 0.5), hi = SIMD2(max(a.x, b.x) + 0.5, max(a.z, b.z) + 0.5)
        let near = surfaces.contains { $0.owner != owner && $0.priority < priority && $0.maxX >= lo.x && $0.minX <= hi.x && $0.maxZ >= lo.y && $0.minZ <= hi.y }
        guard near else { return [(t0, t1)] }
        let length = simd_length(b - a) * (t1 - t0)
        let n = max(1, Int((length / Self.sampleStep).rounded(.up)))
        var runs: [(Double, Double)] = []
        var start: Double?
        for k in 0..<n {
            let ta = t0 + (t1 - t0) * Double(k) / Double(n), tb = t0 + (t1 - t0) * Double(k + 1) / Double(n)
            let m = a + (b - a) * ((ta + tb) / 2)
            if covers(x: m.x, z: m.z, y: m.y, excluding: owner, beating: priority) {
                if let s = start { runs.append((s, ta)); start = nil }
            } else if start == nil { start = ta }
        }
        if let s = start { runs.append((s, t1)) }
        return runs
    }
}
