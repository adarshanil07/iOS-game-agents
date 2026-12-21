// Owner: gameplay-engineer. Pure geometry accumulation: no RealityKit, so it is unit-testable on the Mac.
import simd

/// One merged triangle list sharing a material. Flat-shaded: every face owns its vertices.
struct MeshBatch: Sendable {
    var positions: [SIMD3<Float>] = []
    var normals: [SIMD3<Float>] = []
    /// Planar-projected coordinates in metres (the material's texture transform scales them to tiles).
    var uvs: [SIMD2<Float>] = []
    var indices: [UInt32] = []

    var triangleCount: Int { indices.count / 3 }
    var isEmpty: Bool { indices.isEmpty }

    /// Adds a triangle. The winding is flipped if needed so the face looks toward `facing`.
    mutating func addTriangle(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, facing: SIMD3<Float>, uv: SIMD2<Float>? = nil) {
        var b = b, c = c
        var n = simd_cross(b - a, c - a)
        let len = simd_length(n)
        guard len > 1e-9, len.isFinite else { return }
        n /= len
        if simd_dot(n, facing) < 0 { swap(&b, &c); n = -n }
        let base = UInt32(positions.count)
        positions.append(contentsOf: [a, b, c])
        normals.append(contentsOf: [n, n, n])
        if let uv { uvs.append(contentsOf: [uv, uv, uv]) } else { uvs.append(contentsOf: [Self.planarUV(a, n), Self.planarUV(b, n), Self.planarUV(c, n)]) }
        indices.append(contentsOf: [base, base + 1, base + 2])
    }

    /// Projects along the dominant normal axis so floors, roofs and walls all get undistorted coordinates.
    static func planarUV(_ p: SIMD3<Float>, _ n: SIMD3<Float>) -> SIMD2<Float> {
        let ax = abs(n.x), ay = abs(n.y), az = abs(n.z)
        if ay >= ax, ay >= az { return SIMD2(p.x, p.z) }
        return ax >= az ? SIMD2(p.z, p.y) : SIMD2(p.x, p.y)
    }

    mutating func addQuad(_ a: SIMD3<Float>, _ b: SIMD3<Float>, _ c: SIMD3<Float>, _ d: SIMD3<Float>, facing: SIMD3<Float>, uv: SIMD2<Float>? = nil) {
        addTriangle(a, b, c, facing: facing, uv: uv)
        addTriangle(a, c, d, facing: facing, uv: uv)
    }
}

/// Ear-clipping triangulation of a simple plan-view polygon (no holes).
enum PolygonTriangulator {
    /// Returns triangle index triples into `points`. Falls back to a fan if the polygon is degenerate.
    static func triangulate(_ points: [SIMD2<Double>]) -> [Int] {
        var pts = points
        if pts.count > 1, pts.first == pts.last { pts.removeLast() }
        let n = pts.count
        guard n >= 3 else { return [] }
        let ccw = signedArea(pts) > 0
        var remaining = Array(0..<n)
        var out: [Int] = []
        out.reserveCapacity((n - 2) * 3)
        var guardCount = 0, start = 0
        while remaining.count > 3, guardCount < n * n {
            guardCount += 1
            var clipped = false
            // Resume after the last ear so the search is not restarted from the first vertex each time (near O(n^2)).
            for k in 0..<remaining.count {
                let i = (start + k) % remaining.count
                let ia = remaining[(i + remaining.count - 1) % remaining.count]
                let ib = remaining[i]
                let ic = remaining[(i + 1) % remaining.count]
                let a = pts[ia], b = pts[ib], c = pts[ic]
                let cross = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
                if (ccw ? cross : -cross) <= 1e-9 { continue }
                var inside = false
                for other in remaining where other != ia && other != ib && other != ic {
                    if pts[other] != a, pts[other] != b, pts[other] != c, contains(a, b, c, pts[other]) { inside = true; break }
                }
                if inside { continue }
                out.append(contentsOf: [ia, ib, ic])
                remaining.remove(at: i)
                start = max(i - 1, 0)
                clipped = true
                break
            }
            if !clipped { break }
        }
        if remaining.count == 3 {
            out.append(contentsOf: remaining)
        } else if remaining.count > 3 {
            for i in 1..<(remaining.count - 1) { out.append(contentsOf: [remaining[0], remaining[i], remaining[i + 1]]) }
        }
        return out
    }

    static func signedArea(_ p: [SIMD2<Double>]) -> Double {
        var s = 0.0
        for i in 0..<p.count {
            let a = p[i], b = p[(i + 1) % p.count]
            s += a.x * b.y - b.x * a.y
        }
        return s / 2
    }

    private static func contains(_ a: SIMD2<Double>, _ b: SIMD2<Double>, _ c: SIMD2<Double>, _ p: SIMD2<Double>) -> Bool {
        func side(_ p1: SIMD2<Double>, _ p2: SIMD2<Double>, _ p3: SIMD2<Double>) -> Double {
            (p1.x - p3.x) * (p2.y - p3.y) - (p2.x - p3.x) * (p1.y - p3.y)
        }
        let d1 = side(p, a, b), d2 = side(p, b, c), d3 = side(p, c, a)
        let neg = d1 < 0 || d2 < 0 || d3 < 0
        let pos = d1 > 0 || d2 > 0 || d3 > 0
        return !(neg && pos)
    }
}
