// Owner: gameplay-engineer (T-098). surface(at:), barrier(near:) and junction polygons. Allocation-free.
import CoreContracts

extension RoadGraph {
    /// A query point matches a surface or barrier only if its height is within this many metres (stacked roads are told apart).
    static var levelToleranceMetres: Double { 3 }
    /// Segments within this height of the closest one count as the same level when picking the surface under a point.
    static var levelBandMetres: Double { 0.5 }
    /// Half the width of a painted line (a 100 mm line).
    static var lineHalfWidthMetres: Double { 0.05 }

    // MARK: Junction polygons

    /// The junction whose paved polygon contains the point on its level, if any (format 2 data).
    public func junction(at position: Vec3) -> JunctionID? {
        guard let i = junctionArea(at: position) else { return nil }
        return junctions[Int(junctionAreas[i].junction)].id
    }

    /// Index into `junctionAreas` of the polygon holding the point (islands included), nearest in height.
    func junctionArea(at position: Vec3) -> Int? {
        let x = position.x, z = position.z
        guard let r = junctionGrid.cells(minX: x, minZ: z, maxX: x, maxZ: z) else { return nil }
        var best: Int?
        var bestDy = Double.infinity
        for row in r.r0...r.r1 {
            for col in r.c0...r.c1 {
                let cell = row * junctionGrid.cols + col
                var k = Int(junctionGrid.starts[cell]); let end = Int(junctionGrid.starts[cell + 1])
                while k < end {
                    let i = Int(junctionGrid.items[k]); k += 1
                    let area = junctionAreas[i]
                    let dy = abs(position.y - area.height(x, z))
                    guard dy <= Self.levelToleranceMetres, dy < bestDy,
                          contains(x, z, start: Int(area.pointStart), count: Int(area.pointCount)) else { continue }
                    best = i; bestDy = dy
                }
            }
        }
        return best
    }

    /// Even-odd point in polygon test over `junctionPoints[start ..< start + count]`.
    func contains(_ x: Double, _ z: Double, start: Int, count: Int) -> Bool {
        var inside = false
        var j = start + count - 1
        for i in start..<(start + count) {
            let a = junctionPoints[i], b = junctionPoints[j]
            if (a.y > z) != (b.y > z), x < (b.x - a.x) * (z - a.y) / (b.y - a.y) + a.x { inside.toggle() }
            j = i
        }
        return inside
    }

    // MARK: surface(at:)

    public func surface(at position: Vec3) -> SurfaceSample? {
        if let i = junctionArea(at: position) { return junctionSurface(i, position) }
        return roadSurface(position)
    }

    private func junctionSurface(_ i: Int, _ p: Vec3) -> SurfaceSample {
        let area = junctionAreas[i]
        var kind = RoadSurfaceKind.asphalt
        var height = area.height(p.x, p.z)
        for k in Int(area.islandStart)..<Int(area.islandStart + area.islandCount) {
            let island = junctionIslands[k]
            guard contains(p.x, p.z, start: Int(island.pointStart), count: Int(island.pointCount)) else { continue }
            if island.raised { kind = .kerb; height += area.kerbHeight } else { kind = .line }
            break
        }
        let norm = (area.gx * area.gx + area.gz * area.gz + 1).squareRoot()
        return SurfaceSample(kind: kind, height: height, normal: Vec3(-area.gx / norm, 1 / norm, -area.gz / norm), road: nil)
    }

    /// Lower rank wins when two roads cover the same point (a verge of one carriageway never hides the lanes of another).
    private func rank(_ kind: RoadSurfaceKind) -> Int {
        switch kind {
        case .asphalt, .line: 0
        case .hardShoulder: 1
        case .kerb: 2
        case .verge, .gravel: 3
        }
    }

    private func roadSurface(_ p: Vec3) -> SurfaceSample? {
        let x = p.x, z = p.z
        guard let r = roadGrid.cells(minX: x, minZ: z, maxX: x, maxZ: z) else { return nil }
        // Order-independent (T-118): the lowest rank wins; among that rank's segments, those within `levelBand` of the closest
        // level are "the same level" and the one nearest the point decides (ties: lower segment index). The band is measured
        // from the single minimum dy, so the rule does not depend on the order segments are visited (a chained pairwise
        // tolerance is not transitive).
        var bestRank = Int.max, minDy = Double.infinity
        func forEachCandidate(_ body: (Int, SurfaceSample, Double, Double) -> Void) {
            for row in r.r0...r.r1 {
                for col in r.c0...r.c1 {
                    let cell = row * roadGrid.cols + col
                    var k = Int(roadGrid.starts[cell]); let end = Int(roadGrid.starts[cell + 1])
                    while k < end {
                        let si = Int(roadGrid.items[k]); k += 1
                        guard let (sample, dy, d2) = sample(segment: si, x, z, p.y) else { continue }
                        body(si, sample, dy, d2)
                    }
                }
            }
        }
        forEachCandidate { _, sample, dy, _ in
            let rk = rank(sample.kind)
            if rk < bestRank { bestRank = rk; minDy = dy } else if rk == bestRank { minDy = Swift.min(minDy, dy) }
        }
        var best: SurfaceSample?
        var bestD2 = Double.infinity, bestIndex = Int.max
        forEachCandidate { si, sample, dy, d2 in
            guard rank(sample.kind) == bestRank, dy <= minDy + Self.levelBandMetres else { return }
            if d2 < bestD2 || (d2 == bestD2 && si < bestIndex) { best = sample; bestD2 = d2; bestIndex = si }
        }
        return best
    }

    /// What lies under (x, z) according to one segment's road, and the height difference to `y`; nil if the segment does not cover it.
    private func sample(segment si: Int, _ x: Double, _ z: Double, _ y: Double) -> (SurfaceSample, Double, Double)? {
        let seg = segments[si]
        let record = records[Int(seg.road)]
        let px = x - seg.ax, pz = z - seg.az
        let along = px * seg.dx + pz * seg.dz
        // Only the two ends of a road stop the surface; between segments the nearest piece fills the wedge at a corner.
        if si == record.firstSegment, along < 0 { return nil }
        if si == record.firstSegment + record.segmentCount - 1, along > seg.len { return nil }
        let u = Swift.min(Swift.max(along, 0), seg.len)
        let s = (px - seg.dx * u) * -seg.dz + (pz - seg.dz * u) * seg.dx    // right of travel
        let t = seg.len > 0 ? u / seg.len : 0
        let base = seg.ay + (seg.by - seg.ay) * t
        let dy = abs(y - base)
        guard dy <= Self.levelToleranceMetres else { return nil }
        var laneLeft = seg.leftEdge, laneRight = seg.rightEdge
        if let taper = seg.taper {
            let e = DrivableEdges(width: seg.width, taper: taper, atDistance: seg.cum + u)
            laneLeft = e.left; laneRight = e.right
        }
        let slope = seg.len > 0 ? (seg.by - seg.ay) / seg.len : 0
        let norm = (slope * slope + 1).squareRoot()
        let normal = Vec3(-slope * seg.dx / norm, 1 / norm, -slope * seg.dz / norm)
        let ex = px - seg.dx * u, ez = pz - seg.dz * u
        let d2 = ex * ex + ez * ez
        func make(_ kind: RoadSurfaceKind, _ h: Double) -> (SurfaceSample, Double, Double) {
            (SurfaceSample(kind: kind, height: h, normal: normal, road: record.id), dy, d2)
        }
        if s >= laneLeft, s <= laneRight {
            if isOnLine(record, seg, s, laneLeft, laneRight) { return make(.line, base) }
            return make(.asphalt, base)
        }
        guard let edges = record.edges else { return nil }
        let right = s > laneRight
        let side = right ? edges.right : edges.left
        guard let band = side.band(atOffset: right ? s - laneRight : laneLeft - s) else { return nil }
        return make(band.surfaceKind, base + band.heightMetres)
    }

    /// Lane dividers and the edge line (when the profile has one) are painted lines.
    private func isOnLine(_ record: RoadRecord, _ seg: Segment, _ s: Double, _ laneLeft: Double, _ laneRight: Double) -> Bool {
        let half = Self.lineHalfWidthMetres
        let last = record.lanes.count - 1
        let first = Int(seg.laneStart)
        for l in 0..<last {
            // Right boundary of lane l.
            let boundary = laneOffsets[first + l] + record.lanes[l].widthMetres / 2
            if abs(s - boundary) <= half { return true }
        }
        guard let edges = record.edges else { return false }
        if edges.left.edgeLine, s - laneLeft <= half { return true }
        if edges.right.edgeLine, laneRight - s <= half { return true }
        return false
    }

    // MARK: barrier(near:maxDistance:)

    public func barrier(near position: Vec3, maxDistance: Double) -> BarrierHit? {
        let x = position.x, z = position.z
        guard !barrierSegs.isEmpty,
              let r = barrierGrid.cells(minX: x - maxDistance, minZ: z - maxDistance, maxX: x + maxDistance, maxZ: z + maxDistance) else { return nil }
        var best = -1
        var bestD2 = maxDistance * maxDistance
        var bestU = 0.0
        for row in r.r0...r.r1 {
            for col in r.c0...r.c1 {
                let cell = row * barrierGrid.cols + col
                var k = Int(barrierGrid.starts[cell]); let end = Int(barrierGrid.starts[cell + 1])
                while k < end {
                    let i = Int(barrierGrid.items[k]); k += 1
                    let b = barrierSegs[i]
                    let dx = b.bx - b.ax, dz = b.bz - b.az
                    let len2 = dx * dx + dz * dz
                    let u = len2 > 0 ? Swift.min(Swift.max(((x - b.ax) * dx + (z - b.az) * dz) / len2, 0), 1) : 0
                    let cx = b.ax + dx * u - x, cz = b.az + dz * u - z
                    let d2 = cx * cx + cz * cz
                    let baseY = b.ay + (b.by - b.ay) * u
                    guard d2 < bestD2 || (d2 == bestD2 && best < 0), abs(position.y - baseY) <= Self.levelToleranceMetres else { continue }
                    best = i; bestD2 = d2; bestU = u
                }
            }
        }
        guard best >= 0 else { return nil }
        let b = barrierSegs[best]
        let px = b.ax + (b.bx - b.ax) * bestU, pz = b.az + (b.bz - b.az) * bestU
        let py = b.ay + (b.by - b.ay) * bestU
        // The face towards the query point; exactly on the line, the stored (outward) side.
        let side = (x - px) * b.nx + (z - pz) * b.nz
        let sign = side < 0 ? -1.0 : 1.0
        return BarrierHit(kind: b.kind, point: Vec3(px, py, pz), normal: Vec2(b.nx * sign, b.nz * sign), distance: bestD2.squareRoot(),
                          heightMetres: b.height)
    }
}
