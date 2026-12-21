// Owner: map-data task (gameplay-engineer). T-097: structures as data (decks, piers, retaining walls, portals), the
// terrain height grid, and vertical curves (smooth profiles, no kinks). GameWorld draws these, it does not guess them.
import CoreContracts
import Foundation

enum Structures {
    static let parapetClearanceMetres = 0.6   // deck edge beyond the paved width
    static let pierSpacingMetres = 24.0
    static let pierEndSetbackMetres = 8.0
    static let minPierHeightMetres = 1.8
    static let wallMarginMetres = 1.0
    static let cuttingSlope = 2.0             // horizontal metres per metre of height on embankments and cuttings
    static let terrainCellMetres = 12.0
    static let terrainPadMetres = 60.0

    static func halfWidth(_ r: RoadData) -> Double { JunctionSurfaces.halfWidth(r) }

    /// Decks, piers, walls and portals for every bridge, underpass and tunnel road.
    static func build(roads: [RoadData]) -> StructureData {
        var s = StructureData()
        let ground = roads.filter { $0.structure == .ground && $0.role != .scenery && abs(($0.centreline.map(\.y).reduce(0, +)) / Double(max($0.centreline.count, 1))) < 1.5 }
            .map { (Polyline($0.centreline), halfWidth($0) + 1.0) }
        for r in roads where r.centreline.count >= 2 {
            let line = Polyline(r.centreline)
            let hw = halfWidth(r)
            switch r.structure {
            case .bridge:
                let left = offsetPolyline(r.centreline, by: -(hw + parapetClearanceMetres))
                let right = offsetPolyline(r.centreline, by: hw + parapetClearanceMetres)
                var outline = (left + right.reversed()).map { Plan.xz($0) }
                if areaNorthUp(outline) < 0 { outline.reverse() }
                let top = r.centreline.map(\.y).min() ?? 0
                s.decks.append(StructureData.Deck(outline: outline.map(q), topHeightMetres: q(top), thicknessMetres: Defaults.deckThicknessMetres,
                                                  roads: [r.id], parapet: .parapet, source: r.source))
                var d = pierEndSetbackMetres
                while d < line.total - pierEndSetbackMetres {
                    let at = line.sample(d)
                    let height = at.pos.y - Defaults.deckThicknessMetres
                    let clash = ground.contains { $0.0.project(Plan.xz(at.pos)).offset < $0.1 }
                    if height >= minPierHeightMetres, !clash {
                        s.piers.append(StructureData.Pier(base: q(Vec3(at.pos.x, 0, at.pos.z)), heightMetres: q(height),
                                                          size: Vec2(min(max(hw * 0.4, 1.4), 3.0), 1.4), yaw: q(yaw(from: at.dir))))
                    }
                    d += pierSpacingMetres
                }
            case .underpass, .tunnel:
                let depth = max(0.5, -(r.centreline.map(\.y).min() ?? 0) + 0.3)
                for side in [-1.0, 1.0] {
                    s.walls.append(StructureData.Wall(kind: r.structure == .tunnel ? .tunnel : .retaining,
                                                      line: offsetPolyline(r.centreline, by: side * (hw + wallMarginMetres)).map(q),
                                                      heightMetres: q(depth)))
                }
                for atEnd in [false, true] {
                    let p = atEnd ? r.centreline[r.centreline.count - 1] : r.centreline[0]
                    guard abs(p.y) < 1.0 else { continue }
                    let dir = line.sample(atEnd ? line.total : 0).dir
                    let out = atEnd ? dir : Vec2(-dir.x, -dir.y)
                    s.portals.append(StructureData.Portal(pose: Pose(position: q(p), yaw: q(yaw(from: out))), widthMetres: q(2 * hw + 2 * wallMarginMetres), heightMetres: 5.2))
                }
            case .ground:
                continue
            }
        }
        return s
    }

    /// Flat ground, lowered under cuttings and raised under embankments so verges meet the road surface.
    static func terrain(roads: [RoadData], bounds: Bounds2) -> TerrainData? {
        var cell = terrainCellMetres
        var lo = Vec2(bounds.min.x - terrainPadMetres, bounds.min.y - terrainPadMetres)
        let hi = Vec2(bounds.max.x + terrainPadMetres, bounds.max.y + terrainPadMetres)
        while Int((hi.x - lo.x) / cell) * Int((hi.y - lo.y) / cell) > 260_000 { cell *= 1.25 }
        lo = Vec2((lo.x / cell).rounded(.down) * cell, (lo.y / cell).rounded(.down) * cell)
        let cols = Int((hi.x - lo.x) / cell) + 2, rows = Int((hi.y - lo.y) / cell) + 2
        var h = [Double](repeating: 0, count: cols * rows)
        for r in roads where r.role != .scenery && r.structure != .bridge && r.centreline.count >= 2 {
            let hw = halfWidth(r) + 1.0
            for k in 1..<r.centreline.count {
                let a = r.centreline[k - 1], b = r.centreline[k]
                let y = (a.y + b.y) / 2
                guard abs(y) > 0.4 else { continue }
                let reach = hw + cuttingSlope * abs(y) + cell
                let lo2 = (min(a.x, b.x) - reach, min(a.z, b.z) - reach), hi2 = (max(a.x, b.x) + reach, max(a.z, b.z) + reach)
                let c0 = max(0, Int((lo2.0 - lo.x) / cell)), c1 = min(cols - 1, Int((hi2.0 - lo.x) / cell) + 1)
                let r0 = max(0, Int((lo2.1 - lo.y) / cell)), r1 = min(rows - 1, Int((hi2.1 - lo.y) / cell) + 1)
                guard c0 <= c1, r0 <= r1 else { continue }
                let ab = Plan.xz(b - a), l2 = max(ab.x * ab.x + ab.y * ab.y, 1e-9)
                for row in r0...r1 {
                    for col in c0...c1 {
                        let p = Vec2(lo.x + Double(col) * cell, lo.y + Double(row) * cell)
                        let t = min(max(((p - Plan.xz(a)).x * ab.x + (p - Plan.xz(a)).y * ab.y) / l2, 0), 1)
                        let d = dist(p, Plan.xz(a) + ab * t)
                        let fall = min(max((d - hw) / (cuttingSlope * abs(y)), 0), 1)
                        let target = y > 0 ? (y - 0.4) * (1 - fall) : y * (1 - fall)
                        let i = row * cols + col
                        h[i] = y > 0 ? max(h[i], target) : min(h[i], target)
                    }
                }
            }
        }
        return TerrainData(origin: lo, cellMetres: cell, columns: cols, rows: rows, heights: h.map { q($0) })
    }

    // MARK: Vertical curves

    /// Smooths the height profile of one road with an odd-symmetric (end-pinned) triangular kernel, so ramps blend into
    /// decks without kinks and both ends keep their heights (joints with the next road stay level).
    static func smoothedHeights(_ pts: [Vec3], window: Double = 30) -> [Vec3] {
        guard pts.count >= 3 else { return pts }
        let line = Polyline(pts)
        guard line.total > 2 * window / 3, (pts.map(\.y).max() ?? 0) - (pts.map(\.y).min() ?? 0) > 0.3 else { return pts }
        let step = 2.0
        let n = Int(line.total / step) + 1
        func profile(_ s: Double) -> Double {
            var lo = 0, hi = pts.count - 1
            if s <= 0 { return pts[0].y }
            if s >= line.total { return pts[hi].y }
            while hi - lo > 1 { let m = (lo + hi) / 2; if line.cum[m] <= s { lo = m } else { hi = m } }
            let t = (s - line.cum[lo]) / max(line.cum[hi] - line.cum[lo], 1e-9)
            return pts[lo].y + (pts[hi].y - pts[lo].y) * t
        }
        let y0 = pts[0].y, y1 = pts[pts.count - 1].y
        func ext(_ i: Int, _ f: [Double]) -> Double {
            if i < 0 { return 2 * y0 - f[min(-i, f.count - 1)] }
            if i >= f.count { return 2 * y1 - f[max(2 * (f.count - 1) - i, 0)] }
            return f[i]
        }
        var f = (0..<n).map { profile(Double($0) * step) }
        f[n - 1] = y1
        let half = Int(window / step / 2)
        for _ in 0..<2 {
            var g = f
            for i in 0..<n {
                var acc = 0.0, wsum = 0.0
                for k in -half...half {
                    let w = Double(half + 1 - abs(k))
                    acc += w * ext(i + k, f); wsum += w
                }
                g[i] = acc / wsum
            }
            f = g
        }
        return pts.indices.map { i in
            let s = min(line.cum[i], line.total)
            let u = min(s / step, Double(n - 1))
            let a = Int(u), b = min(a + 1, n - 1)
            let y = f[a] + (f[b] - f[a]) * (u - Double(a))
            return q(Vec3(pts[i].x, i == 0 ? y0 : i == pts.count - 1 ? y1 : y, pts[i].z))
        }
    }

    /// Steepest slope over any 10 m of the centreline.
    static func maxGrade(_ pts: [Vec3]) -> Double {
        let line = Polyline(pts)
        var worst = 0.0
        var s = 0.0
        while s + 10 <= line.total {
            worst = max(worst, abs(line.sample(s + 10).pos.y - line.sample(s).pos.y) / 10)
            s += 5
        }
        return worst
    }
}
