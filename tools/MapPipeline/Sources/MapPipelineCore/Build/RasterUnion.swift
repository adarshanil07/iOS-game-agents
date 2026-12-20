// Owner: map-data task (gameplay-engineer). T-097: plan-view helpers for format 2: sideways offsets, polygon
// simplification, and a raster union of road ribbons (stamp, close, trace) that gives junction outlines with holes.
import CoreContracts
import Foundation

func rightNormal(_ d: Vec2) -> Vec2 { Vec2(-d.y, d.x) }

/// Offsets a polyline sideways (positive = right of travel), mitred with a limit. Heights are kept.
func offsetPolyline(_ pts: [Vec3], by d: Double) -> [Vec3] {
    guard pts.count >= 2 else { return pts }
    var out: [Vec3] = []
    out.reserveCapacity(pts.count)
    for i in pts.indices {
        var n = Vec2(0, 0)
        var k = 0
        if i > 0 {
            let t = Plan.xz(pts[i] - pts[i - 1]), l = max(length(t), 1e-9)
            n += rightNormal(t / l); k += 1
        }
        if i < pts.count - 1 {
            let t = Plan.xz(pts[i + 1] - pts[i]), l = max(length(t), 1e-9)
            n += rightNormal(t / l); k += 1
        }
        let nl = max(length(n), 1e-9)
        let scale = k == 2 ? min(2 / nl, 2.0) : 1.0
        let u = n / nl
        out.append(Vec3(pts[i].x + u.x * d * scale, pts[i].y, pts[i].z + u.y * d * scale))
    }
    return out
}

/// Douglas-Peucker on an open polyline.
func simplify(_ pts: [Vec2], tolerance: Double) -> [Vec2] {
    guard pts.count > 2 else { return pts }
    var keep = [Bool](repeating: false, count: pts.count)
    keep[0] = true; keep[pts.count - 1] = true
    var stack = [(0, pts.count - 1)]
    while let (a, b) = stack.popLast() {
        guard b > a + 1 else { continue }
        let pa = pts[a], pb = pts[b]
        let ab = pb - pa
        let l = max(length(ab), 1e-9)
        var worst = 0.0, at = -1
        for i in (a + 1)..<b {
            let ap = pts[i] - pa
            let d = abs(ap.x * ab.y - ap.y * ab.x) / l
            if d > worst { worst = d; at = i }
        }
        if worst > tolerance, at >= 0 { keep[at] = true; stack.append((a, at)); stack.append((at, b)) }
    }
    return pts.indices.filter { keep[$0] }.map { pts[$0] }
}

/// A raster mask over a plan-view box.
struct Mask {
    let origin: Vec2
    let cell: Double
    let cols: Int
    let rows: Int
    var on: [Bool]

    init(min lo: Vec2, max hi: Vec2, cell: Double, pad: Double) {
        self.cell = cell
        origin = Vec2(lo.x - pad, lo.y - pad)
        cols = Int(((hi.x - lo.x) + 2 * pad) / cell) + 2
        rows = Int(((hi.y - lo.y) + 2 * pad) / cell) + 2
        on = [Bool](repeating: false, count: cols * rows)
    }

    /// Marks every cell centre inside the convex quad (any winding).
    mutating func stamp(quad: [Vec2]) {
        var lo = quad[0], hi = quad[0]
        for p in quad { lo = Vec2(min(lo.x, p.x), min(lo.y, p.y)); hi = Vec2(max(hi.x, p.x), max(hi.y, p.y)) }
        let i0 = max(0, Int((lo.x - origin.x) / cell) - 1), i1 = min(cols - 1, Int((hi.x - origin.x) / cell) + 1)
        let j0 = max(0, Int((lo.y - origin.y) / cell) - 1), j1 = min(rows - 1, Int((hi.y - origin.y) / cell) + 1)
        guard i0 <= i1, j0 <= j1 else { return }
        for j in j0...j1 {
            for i in i0...i1 {
                let c = Vec2(origin.x + (Double(i) + 0.5) * cell, origin.y + (Double(j) + 0.5) * cell)
                var pos = false, neg = false
                for k in 0..<quad.count {
                    let a = quad[k], b = quad[(k + 1) % quad.count]
                    let cr = (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
                    if cr > 0 { pos = true } else if cr < 0 { neg = true }
                }
                if !(pos && neg) { on[j * cols + i] = true }
            }
        }
    }

    /// Squared distance (in cells) from each cell to the nearest cell whose value equals `target`.
    private func squaredDistance(to target: Bool) -> [Double] {
        let inf = 1e20
        var f = [Double](repeating: inf, count: cols * rows)
        for k in on.indices where on[k] == target { f[k] = 0 }
        func pass(_ values: inout [Double], count: Int, lines: Int, stride: Int, lineStride: Int) {
            var v = [Int](repeating: 0, count: count), z = [Double](repeating: 0, count: count + 1)
            var d = [Double](repeating: 0, count: count)
            for line in 0..<lines {
                let base = line * lineStride
                for i in 0..<count { d[i] = values[base + i * stride] }
                var k = 0
                v[0] = 0; z[0] = -inf; z[1] = inf
                if count > 1 {
                    for q in 1..<count {
                        var s = ((d[q] + Double(q * q)) - (d[v[k]] + Double(v[k] * v[k]))) / Double(2 * q - 2 * v[k])
                        while s <= z[k] {
                            k -= 1
                            s = ((d[q] + Double(q * q)) - (d[v[k]] + Double(v[k] * v[k]))) / Double(2 * q - 2 * v[k])
                        }
                        k += 1; v[k] = q; z[k] = s; z[k + 1] = inf
                    }
                }
                k = 0
                for q in 0..<count {
                    while z[k + 1] < Double(q) { k += 1 }
                    let p = v[k]
                    values[base + q * stride] = Double((q - p) * (q - p)) + d[p]
                }
            }
        }
        pass(&f, count: cols, lines: rows, stride: 1, lineStride: cols)
        pass(&f, count: rows, lines: cols, stride: cols, lineStride: 1)
        return f
    }

    /// Morphological closing with a disc of `radius` metres: fills notches and rounds concave corners (kerb radii).
    mutating func close(radius: Double) {
        let r2 = (radius / cell) * (radius / cell)
        let toOn = squaredDistance(to: true)
        var grown = on
        for k in on.indices where toOn[k] <= r2 { grown[k] = true }
        on = grown
        let toOff = squaredDistance(to: false)
        for k in on.indices where toOff[k] <= r2 { on[k] = false }
    }

    /// Boundary loops of the mask (inside on the left of each directed edge), world coordinates, unsimplified.
    func loops() -> [[Vec2]] {
        let w = cols + 1
        var next: [Int: [Int]] = [:]
        func corner(_ i: Int, _ j: Int) -> Int { j * w + i }
        func at(_ i: Int, _ j: Int) -> Bool { i >= 0 && j >= 0 && i < cols && j < rows && on[j * cols + i] }
        for j in 0..<rows {
            for i in 0..<cols where on[j * cols + i] {
                if !at(i, j - 1) { next[corner(i, j), default: []].append(corner(i + 1, j)) }
                if !at(i + 1, j) { next[corner(i + 1, j), default: []].append(corner(i + 1, j + 1)) }
                if !at(i, j + 1) { next[corner(i + 1, j + 1), default: []].append(corner(i, j + 1)) }
                if !at(i - 1, j) { next[corner(i, j + 1), default: []].append(corner(i, j)) }
            }
        }
        var out: [[Vec2]] = []
        for start in next.keys.sorted() {
            while let first = next[start]?.last {
                var loop: [Int] = [start]
                var cur = start, nxt = first
                next[start]?.removeLast()
                var guardCount = 0
                while nxt != start, guardCount < 4_000_000 {
                    loop.append(nxt)
                    cur = nxt
                    guard let n = next[cur]?.popLast() else { break }
                    nxt = n
                    guardCount += 1
                }
                out.append(loop.map { Vec2(origin.x + Double($0 % w) * cell, origin.y + Double($0 / w) * cell) })
            }
        }
        return out
    }
}

/// Douglas-Peucker on a closed loop: split at the point farthest from the first so the anchor chord is not degenerate.
func simplifyLoop(_ loop: [Vec2], tolerance: Double) -> [Vec2] {
    guard loop.count > 4 else { return loop }
    var far = 1
    for i in loop.indices where dist(loop[i], loop[0]) > dist(loop[far], loop[0]) { far = i }
    let a = simplify(Array(loop[0...far]), tolerance: tolerance)
    let b = simplify(Array(loop[far...]) + [loop[0]], tolerance: tolerance)
    return a + b.dropFirst().dropLast()
}
