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
        /// Edge offsets at each point (left negative) when the road starts with a taper; empty otherwise.
        var left: [Double] = []
        var right: [Double] = []
    }

    /// One segment of one surface, with its plan box padded by the half width (nothing farther can lie on it).
    private struct Entry: Sendable {
        var surface: Int32, segment: Int32
        var minX: Double, maxX: Double, minZ: Double, maxZ: Double
    }

    private struct Cell: Hashable, Sendable { var x: Int32, z: Int32 }

    /// Points on a surface closer than this to its edge still count as outside (adjoining roads just touch).
    static let edgeMargin = 0.15
    static let heightTolerance = 1.0
    static let sampleStep = 0.5
    /// Side of a grid cell in metres; segments are listed in every cell their padded box touches.
    static let cellSize = 16.0

    private(set) var surfaces: [Surface] = []
    private var grid: [Cell: [Entry]] = [:]
    /// Count of point-to-segment tests made so far (a work measure for tests; not used by the geometry).
    private(set) var segmentTests = 0

    private static func cell(_ v: Double) -> Int32 { Int32((v / cellSize).rounded(.down)) }

    mutating func add(owner: Int, priority: Int, ribbon: RoadRibbon, halfWidth: Double) {
        let index = Int32(surfaces.count)
        let tapered = ribbon.hasTaper
        surfaces.append(Surface(owner: owner, priority: priority, points: ribbon.points, halfWidth: halfWidth,
                                left: tapered ? ribbon.leftOffset : [], right: tapered ? ribbon.rightOffset : []))
        let pts = ribbon.points
        for i in 0..<max(0, pts.count - 1) {
            let a = pts[i], b = pts[i + 1]
            var halfWidth = halfWidth
            if tapered { halfWidth = max(halfWidth, -ribbon.leftOffset[i], -ribbon.leftOffset[i + 1], ribbon.rightOffset[i], ribbon.rightOffset[i + 1]) }
            let e = Entry(surface: index, segment: Int32(i),
                          minX: min(a.x, b.x) - halfWidth, maxX: max(a.x, b.x) + halfWidth,
                          minZ: min(a.z, b.z) - halfWidth, maxZ: max(a.z, b.z) + halfWidth)
            for cx in Self.cell(e.minX)...Self.cell(e.maxX) {
                for cz in Self.cell(e.minZ)...Self.cell(e.maxZ) { grid[Cell(x: cx, z: cz), default: []].append(e) }
            }
        }
    }

    /// True if the plan point `(x, z)` at height `y` lies on a surface other than `owner`'s, `margin` inside its edge.
    mutating func covers(x: Double, z: Double, y: Double, excluding owner: Int, beating priority: Int = .max, margin: Double = edgeMargin) -> Bool {
        guard let entries = grid[Cell(x: Self.cell(x), z: Self.cell(z))] else { return false }
        var tests = 0
        defer { segmentTests += tests }
        for e in entries where x >= e.minX && x <= e.maxX && z >= e.minZ && z <= e.maxZ {
            let s = surfaces[Int(e.surface)]
            guard s.owner != owner, s.priority < priority else { continue }
            tests += 1
            if Self.onSegment(s, Int(e.segment), x: x, z: z, y: y, margin: margin) { return true }
        }
        return false
    }

    private static func covered(by near: [Entry], _ surfaces: [Surface], x: Double, z: Double, y: Double, tests: inout Int) -> Bool {
        for e in near where x >= e.minX && x <= e.maxX && z >= e.minZ && z <= e.maxZ {
            tests += 1
            if onSegment(surfaces[Int(e.surface)], Int(e.segment), x: x, z: z, y: y, margin: edgeMargin) { return true }
        }
        return false
    }

    static func onSurface(_ s: Surface, x: Double, z: Double, y: Double, margin: Double) -> Bool {
        for i in 0..<(s.points.count - 1) where onSegment(s, i, x: x, z: z, y: y, margin: margin) { return true }
        return false
    }

    private static func onSegment(_ s: Surface, _ i: Int, x: Double, z: Double, y: Double, margin: Double) -> Bool {
        let p = Vec2(x, z)
        let a = s.points[i], b = s.points[i + 1]
        let a2 = Vec2(a.x, a.z), d = Vec2(b.x, b.z) - a2
        let len2 = simd_dot(d, d)
        let t = len2 > 1e-12 ? min(max(simd_dot(p - a2, d) / len2, 0), 1) : 0
        let off = p - (a2 + d * t)
        var r = s.halfWidth - margin
        if !s.left.isEmpty {
            // Tapered start: the edge on each side is interpolated along the segment. Right of travel is (-d.y, d.x).
            let onRight = len2 > 1e-12 ? (-d.y * off.x + d.x * off.y) >= 0 : true
            r = (onRight ? s.right[i] + (s.right[i + 1] - s.right[i]) * t : -(s.left[i] + (s.left[i + 1] - s.left[i]) * t)) - margin
        }
        guard r > 0, simd_dot(off, off) < r * r else { return false }
        return abs(a.y + (b.y - a.y) * t - y) < heightTolerance
    }

    /// Every other surface's segment (that outranks `priority`) whose padded box touches the plan box `lo...hi`, once each.
    private func segmentsNear(owner: Int, priority: Int, lo: SIMD2<Double>, hi: SIMD2<Double>) -> [Entry] {
        var out: [Entry] = []
        let c0x = Self.cell(lo.x), c1x = Self.cell(hi.x), c0z = Self.cell(lo.y), c1z = Self.cell(hi.y)
        for cx in c0x...c1x {
            for cz in c0z...c1z {
                guard let entries = grid[Cell(x: cx, z: cz)] else { continue }
                for e in entries where e.maxX >= lo.x && e.minX <= hi.x && e.maxZ >= lo.y && e.minZ <= hi.y {
                    // An entry sits in every cell its box touches; keep it only in the first one this query visits.
                    guard cx == max(Self.cell(e.minX), c0x), cz == max(Self.cell(e.minZ), c0z) else { continue }
                    let s = surfaces[Int(e.surface)]
                    if s.owner != owner && s.priority < priority { out.append(e) }
                }
            }
        }
        return out
    }

    /// Sub-intervals of `[t0, t1]` along segment `i` of `ribbon` (strip centred at lateral `offset`) that stay off
    /// every other surface (for lines: every surface that outranks `priority`). Strips that touch no other segment
    /// return the whole interval without sampling.
    mutating func visibleRuns(owner: Int, priority: Int = .max, ribbon: RoadRibbon, segment i: Int, _ t0: Double, _ t1: Double, offset: Double, endOffset: Double? = nil, step: Double = sampleStep) -> [(Double, Double)] {
        let a = ribbon.edge(i, offset), b = ribbon.edge(i + 1, endOffset ?? offset)
        let lo = SIMD2(min(a.x, b.x) - 0.5, min(a.z, b.z) - 0.5), hi = SIMD2(max(a.x, b.x) + 0.5, max(a.z, b.z) + 0.5)
        let near = segmentsNear(owner: owner, priority: priority, lo: lo, hi: hi)
        guard !near.isEmpty else { return [(t0, t1)] }
        var tests = 0
        defer { segmentTests += tests }
        let length = simd_length(b - a) * (t1 - t0)
        let n = max(1, Int((length / step).rounded(.up)))
        var runs: [(Double, Double)] = []
        var start: Double?
        for k in 0..<n {
            let ta = t0 + (t1 - t0) * Double(k) / Double(n), tb = t0 + (t1 - t0) * Double(k + 1) / Double(n)
            let m = a + (b - a) * ((ta + tb) / 2)
            if Self.covered(by: near, surfaces, x: m.x, z: m.z, y: m.y, tests: &tests) {
                if let s = start { runs.append((s, ta)); start = nil }
            } else if start == nil { start = ta }
        }
        if let s = start { runs.append((s, t1)) }
        return runs
    }
}
