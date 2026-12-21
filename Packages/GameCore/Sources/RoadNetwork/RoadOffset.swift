// Owner: gameplay-engineer (T-098). Offset polylines with mitred corners.
import CoreContracts

/// Offsetting a centre line sideways by a fixed distance, one segment at a time along its own perpendicular, leaves a gap on the outside
/// of a bend and an overlap on the inside (a 12 degree kink moves a 3.5 m offset lane by 0.7 m). The fix is one mitre vector per vertex,
/// shared by the two segments that meet there, so the offset line is continuous by construction.
enum RoadOffset {
    /// Longest mitre vector (1 / cos(half the turn)); sharper turns are shortened so a hairpin cannot throw the line far away.
    /// The vector is still shared by both segments, so the line stays continuous.
    static let maxMitreLength = 3.0

    /// Unit "right of travel" normal of the segment a -> b, as (x, z) = (-dz, dx).
    @inline(__always)
    static func rightNormal(dx: Double, dz: Double) -> (x: Double, z: Double) {
        let len = (dx * dx + dz * dz).squareRoot()
        return len > 1e-12 ? (-dz / len, dx / len) : (0, 0)
    }

    /// Mitre vectors for the vertices of a polyline given as (x, z) points with no zero-length segments. Offsetting vertex `i` by `d`
    /// metres to the right is `point + d * mitre[i]`; the ends use the single adjoining normal.
    static func mitres(_ points: [(x: Double, z: Double)]) -> [(x: Double, z: Double)] {
        let n = points.count
        guard n >= 2 else { return Array(repeating: (0, 0), count: n) }
        var normals: [(x: Double, z: Double)] = []
        normals.reserveCapacity(n - 1)
        for k in 0..<(n - 1) { normals.append(rightNormal(dx: points[k + 1].x - points[k].x, dz: points[k + 1].z - points[k].z)) }
        var out: [(x: Double, z: Double)] = [normals[0]]
        out.reserveCapacity(n)
        if n > 2 {
            for k in 1..<(n - 1) {
                let a = normals[k - 1], b = normals[k]
                let denom = 1 + a.x * b.x + a.z * b.z
                guard denom > 1e-6 else { out.append(b); continue }     // a U-turn: fall back to the outgoing normal
                var mx = (a.x + b.x) / denom, mz = (a.z + b.z) / denom
                let len = (mx * mx + mz * mz).squareRoot()
                if len > maxMitreLength { mx *= maxMitreLength / len; mz *= maxMitreLength / len }
                out.append((mx, mz))
            }
        }
        out.append(normals[n - 2])
        return out
    }
}
