// Owner: gameplay-engineer (T-098). Format 2 data: junction polygons and barrier lines.
import CoreContracts

extension RoadGraphBuilder {
    /// Keeps each junction's paved polygon and islands in flat arrays. `firstIndex` is the index of the section's first junction.
    mutating func addJunctionAreas(_ list: [JunctionData], firstIndex: Int) {
        for (k, junction) in list.enumerated() {
            guard let surface = junction.surface else { continue }
            let pointStart = Int32(junctionPoints.count)
            for p in surface.outline { junctionPoints.append(Vec2(p.x, p.z)) }
            let meanY = surface.outline.reduce(0) { $0 + $1.y } / Double(surface.outline.count)
            let islandStart = Int32(junctionIslands.count)
            for island in surface.islands {
                junctionIslands.append(IslandArea(pointStart: Int32(junctionPoints.count), pointCount: Int32(island.outline.count), raised: island.raised))
                for p in island.outline { junctionPoints.append(Vec2(p.x, p.z)) }
                // A raised island is a low wall (BarrierKind.island), as tall as the junction's kerb.
                if island.raised, surface.kerbHeightMetres > 0 {
                    addLoop(island.outline, kind: .island, height: surface.kerbHeightMetres, outwardOfPolygon: true)
                }
            }
            let plane = Self.fitPlane(surface.outline)
            junctionAreas.append(JunctionArea(junction: Int32(firstIndex + k), pointStart: pointStart, pointCount: Int32(surface.outline.count),
                                              islandStart: islandStart, islandCount: Int32(surface.islands.count), y: meanY,
                                              cx: plane.cx, cz: plane.cz, gx: plane.gx, gz: plane.gz, kerbHeight: surface.kerbHeightMetres))
        }
    }

    /// Least-squares plane y = mean + gx (x - cx) + gz (z - cz) through the outline; flat if the points do not span a plane.
    static func fitPlane(_ pts: [Vec3]) -> (cx: Double, cz: Double, gx: Double, gz: Double) {
        let n = Double(pts.count)
        guard n >= 3 else { return (0, 0, 0, 0) }
        let cx = pts.reduce(0) { $0 + $1.x } / n, cz = pts.reduce(0) { $0 + $1.z } / n, cy = pts.reduce(0) { $0 + $1.y } / n
        var sxx = 0.0, sxz = 0.0, szz = 0.0, sxy = 0.0, szy = 0.0
        for p in pts {
            let dx = p.x - cx, dz = p.z - cz, dy = p.y - cy
            sxx += dx * dx; sxz += dx * dz; szz += dz * dz; sxy += dx * dy; szy += dz * dy
        }
        let det = sxx * szz - sxz * sxz
        guard abs(det) > 1e-9 * max(1, sxx * szz) else { return (cx, cz, 0, 0) }
        return (cx, cz, (sxy * szz - szy * sxz) / det, (szy * sxx - sxy * sxz) / det)
    }

    /// Barrier lines from the section: `BarrierData`, structure walls and the barriers of each road's edge profile.
    mutating func addBarriers(_ s: RouteSectionData) {
        for b in s.barriers { addLine(b.line, kind: b.kind, height: b.heightMetres) }
        for w in s.structures.walls { addLine(w.line, kind: .wall, height: w.heightMetres) }
        for road in s.roads where road.role != .scenery {
            guard let edges = road.edges, edges.left.barrier != nil || edges.right.barrier != nil else { continue }
            var pts: [(x: Double, z: Double)] = [], ys: [Double] = []
            for p in road.centreline {
                if let last = pts.last, (p.x - last.x) * (p.x - last.x) + (p.z - last.z) * (p.z - last.z) < 1e-12 { continue }
                pts.append((p.x, p.z)); ys.append(p.y)
            }
            guard pts.count >= 2 else { continue }
            let mitres = RoadOffset.mitres(pts)
            let half = road.lanes.reduce(0) { $0 + $1.widthMetres } / 2
            for (side, sign) in [(edges.left, -1.0), (edges.right, 1.0)] {
                guard let barrier = side.barrier else { continue }
                let off = sign * (half + barrier.offsetMetres)
                let line = pts.indices.map { Vec3(pts[$0].x + mitres[$0].x * off, ys[$0], pts[$0].z + mitres[$0].z * off) }
                addLine(line, kind: barrier.kind, height: barrier.heightMetres)
            }
        }
    }

    private mutating func addLine(_ line: [Vec3], kind: BarrierKind, height: Double) {
        guard line.count >= 2, height > 0 else { return }
        for k in 0..<(line.count - 1) { addSeg(line[k], line[k + 1], kind: kind, height: height, outward: nil) }
    }

    /// A closed outline. `outwardOfPolygon` makes the stored normal point away from the polygon's inside.
    private mutating func addLoop(_ outline: [Vec3], kind: BarrierKind, height: Double, outwardOfPolygon: Bool) {
        let n = outline.count
        guard n >= 3 else { return }
        var area = 0.0
        for k in 0..<n { let a = outline[k], b = outline[(k + 1) % n]; area += a.x * b.z - b.x * a.z }
        for k in 0..<n { addSeg(outline[k], outline[(k + 1) % n], kind: kind, height: height, outward: area > 0 ? 1 : -1) }
    }

    /// `outward`: +1 = the left of travel is outside (polygon interior on the right), -1 = the right of travel is outside, nil = left.
    private mutating func addSeg(_ a: Vec3, _ b: Vec3, kind: BarrierKind, height: Double, outward: Double?) {
        let dx = b.x - a.x, dz = b.z - a.z
        let len = (dx * dx + dz * dz).squareRoot()
        guard len > 1e-9 else { return }
        // Left of travel is (dz, -dx) in this plan convention (right is (-dz, dx)).
        let side = outward ?? 1
        barrierSegs.append(BarrierSeg(ax: a.x, az: a.z, ay: a.y, bx: b.x, bz: b.z, by: b.y, kind: kind, height: height,
                                      nx: side * dz / len, nz: -side * dx / len))
    }

    func junctionBoxes() -> [Box?] {
        junctionAreas.map { a in
            var box = Box(minX: .infinity, minZ: .infinity, maxX: -.infinity, maxZ: -.infinity)
            for k in Int(a.pointStart)..<Int(a.pointStart + a.pointCount) {
                let p = junctionPoints[k]
                box.minX = Swift.min(box.minX, p.x); box.maxX = Swift.max(box.maxX, p.x)
                box.minZ = Swift.min(box.minZ, p.y); box.maxZ = Swift.max(box.maxZ, p.y)
            }
            return box
        }
    }

    func barrierBoxes() -> [Box?] {
        barrierSegs.map { Box(minX: Swift.min($0.ax, $0.bx), minZ: Swift.min($0.az, $0.bz), maxX: Swift.max($0.ax, $0.bx), maxZ: Swift.max($0.az, $0.bz)) }
    }
}
