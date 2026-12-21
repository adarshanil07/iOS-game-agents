// Owner: gameplay-engineer. Cross-section sweep of a road's edge bands and barriers (route format 2, T-100).
import CoreContracts
import simd

extension RouteGeometry {
    /// Surface a band is drawn with. Paved bands are asphalt, kerb and footway are the kerb concrete, a verge is grass.
    static func surface(of band: EdgeBand.Kind) -> SurfaceKind {
        switch band {
        case .hardShoulder, .strip: .asphalt
        case .kerb, .footway: .kerb
        case .verge: .ground
        case .gravel: .concrete
        }
    }

    /// Sweeps each side's bands outward from the drivable edge: a top strip per band at its height, a riser wherever
    /// the height changes, and a last riser down to the ground. Strips are cut where another road's surface lies on them.
    mutating func addEdgeBands(_ road: RoadData, _ index: Int, _ ribbon: RoadRibbon, edges: EdgeProfile, elevated: Bool) {
        let n = ribbon.points.count
        for (side, offs, sign) in [(edges.left, ribbon.leftOffset, -1.0), (edges.right, ribbon.rightOffset, 1.0)] {
            var cum = 0.0, lastLift = 0.0
            for (bandIndex, band) in side.bands.enumerated() {
                let kind = Self.surface(of: band.kind), lift = band.heightMetres, w = band.widthMetres
                let isLast = bandIndex == side.bands.count - 1
                for i in 0..<(n - 1) {
                    let ia = offs[i] + sign * cum, ib = offs[i + 1] + sign * cum
                    let oa = ia + sign * w, ob = ib + sign * w
                    let out = Vec3(ribbon.right[i].x * sign, 0, ribbon.right[i].z * sign)
                    for (t0, t1) in bandRuns(index, ribbon, segment: i, inner: (ia, ib), outer: (oa, ob), step: kind == .kerb ? 0.2 : JunctionClipper.sampleStep) {
                        // A sliver left between two clipped pieces is dropped (it would only be a stray kerb on a junction).
                        if (t1 - t0) * simd_distance(ribbon.points[i], ribbon.points[i + 1]) < 0.4, t1 - t0 < 0.999 { continue }
                        func p(_ t: Double, _ a: Double, _ b: Double, _ l: Double) -> Vec3 {
                            let u = ribbon.edge(i, a, lift: l), v = ribbon.edge(i + 1, b, lift: l)
                            return u + (v - u) * t
                        }
                        sink.quad(kind, p(t0, ia, ib, lift), p(t1, ia, ib, lift), p(t1, oa, ob, lift), p(t0, oa, ob, lift), facing: Self.up)
                        if abs(lift - lastLift) > 0.01 {
                            sink.quad(kind, p(t0, ia, ib, lastLift), p(t1, ia, ib, lastLift), p(t1, ia, ib, lift), p(t0, ia, ib, lift), facing: lift > lastLift ? -out : out)
                        }
                        if isLast, !elevated, road.structure == .ground {
                            // Outer face down to the ground, unless the drop is a cutting or embankment (terrain takes over).
                            let drop = ribbon.points[i].y + lift - Self.groundY
                            if drop > 0.02, drop < 0.6 {
                                sink.quad(kind, p(t0, oa, ob, Self.groundY - ribbon.points[i].y), p(t1, oa, ob, Self.groundY - ribbon.points[i].y), p(t1, oa, ob, lift), p(t0, oa, ob, lift), facing: out)
                            }
                        }
                    }
                }
                cum += w
                lastLift = lift
            }
            if let barrier = side.barrier {
                addBarrier(barrier, index, ribbon, offsets: offs, sign: sign, baseLift: max(side.band(atOffset: barrier.offsetMetres)?.heightMetres ?? 0, 0))
            }
        }
    }

    /// Where a band strip is off every other road's surface: a wide strip is tested along its inner edge, middle and
    /// outer edge (and the quarter lines when over 1.5 m), and only the parts clear on all three stay (a road crossing at an angle cuts the whole width).
    private mutating func bandRuns(_ index: Int, _ ribbon: RoadRibbon, segment i: Int, inner: (Double, Double), outer: (Double, Double), step: Double) -> [(Double, Double)] {
        let width = abs(outer.0 - inner.0)
        let fractions: [Double] = width > 3 ? [0.5, 0, 1, 0.25, 0.75] : width > 0.5 ? [0.5, 0, 1] : [0.5]
        var runs = [(0.0, 1.0)]
        for f in fractions {
            let a = inner.0 + (outer.0 - inner.0) * f, b = inner.1 + (outer.1 - inner.1) * f
            let other = clipper.visibleRuns(owner: index, ribbon: ribbon, segment: i, 0, 1, offset: a, endOffset: b, step: step)
            var merged: [(Double, Double)] = []
            for (s0, s1) in runs { for (o0, o1) in other where min(s1, o1) - max(s0, o0) > 1e-9 { merged.append((max(s0, o0), min(s1, o1))) } }
            runs = merged
            if runs.isEmpty { break }
        }
        return runs
    }

    /// A barrier beside the carriageway, `offsetMetres` outward from the drivable edge.
    private mutating func addBarrier(_ b: BarrierPlacement, _ index: Int, _ ribbon: RoadRibbon, offsets: [Double], sign: Double, baseLift: Double) {
        let profile = Self.barrierProfile(b.kind, height: b.heightMetres)
        let kind = Self.barrierSurface(b.kind)
        for i in 0..<(ribbon.points.count - 1) {
            let oa = offsets[i] + sign * b.offsetMetres, ob = offsets[i + 1] + sign * b.offsetMetres
            for (t0, t1) in clipper.visibleRuns(owner: index, ribbon: ribbon, segment: i, 0, 1, offset: oa, endOffset: ob) {
                func centre(_ t: Double) -> Vec3 {
                    let u = ribbon.edge(i, oa, lift: baseLift), v = ribbon.edge(i + 1, ob, lift: baseLift)
                    return u + (v - u) * t
                }
                let r = ribbon.right[i]
                sweep(kind, profile, from: centre(t0), to: centre(t1), lateral: simd_normalize(r))
                if b.kind == .steelBeam { addPosts(from: centre(t0), to: centre(t1), lateral: simd_normalize(r), arc: ribbon.arc[i] + (ribbon.arc[i + 1] - ribbon.arc[i]) * t0) }
            }
        }
    }

    static func barrierSurface(_ kind: BarrierKind) -> SurfaceKind {
        switch kind {
        case .steelBeam, .fence: .steel
        case .concreteStep, .parapet, .wall, .island: .concrete
        }
    }

    /// Cross-section as (lateral, height) points walked clockwise (left base, over the top, right base); the quads
    /// between consecutive points face outward.
    static func barrierProfile(_ kind: BarrierKind, height h: Double) -> [(Double, Double)] {
        switch kind {
        case .concreteStep: [(-0.3, 0), (-0.24, 0.28 * h), (-0.1, h), (0.1, h), (0.24, 0.28 * h), (0.3, 0)]
        case .parapet, .wall: [(-0.18, 0), (-0.18, h), (0.18, h), (0.18, 0)]
        case .island: [(-0.15, 0), (-0.15, h), (0.15, h), (0.15, 0)]
        case .steelBeam: [(-0.03, 0.45), (-0.03, 0.85), (0.03, 0.85), (0.03, 0.45)]
        case .fence: [(-0.02, 0.05), (-0.02, h), (0.02, h), (0.02, 0.05)]
        }
    }

    /// Extrudes `profile` from `a` to `b` (both on the profile's lateral zero) as outward-facing quads.
    mutating func sweep(_ kind: SurfaceKind, _ profile: [(Double, Double)], from a: Vec3, to b: Vec3, lateral: Vec3) {
        guard profile.count >= 2, simd_distance(a, b) > 1e-4 else { return }
        for k in 0..<(profile.count - 1) {
            let (l0, h0) = profile[k], (l1, h1) = profile[k + 1]
            let outward = lateral * -(h1 - h0) + Self.up * (l1 - l0)
            let up = Self.up
            sink.quad(kind, a + lateral * l0 + up * h0, b + lateral * l0 + up * h0, b + lateral * l1 + up * h1, a + lateral * l1 + up * h1, facing: outward)
        }
    }

    /// Posts every 3.8 m of a steel beam.
    private mutating func addPosts(from a: Vec3, to b: Vec3, lateral: Vec3, arc: Double) {
        let spacing = 3.8, length = simd_distance(a, b)
        var s = (spacing - arc.truncatingRemainder(dividingBy: spacing)).truncatingRemainder(dividingBy: spacing)
        let d = (b - a) / max(length, 1e-6)
        let yaw = atan2(-d.x, -d.z)
        while s < length {
            sink.box(.steel, base: a + d * s, size: Vec3(0.12, 0.7, 0.12), yaw: yaw)
            s += spacing
        }
    }

    /// Free-standing barriers (gores, island edges) from `route.barriers`.
    mutating func addFreeBarriers(_ route: RouteSectionData) {
        for b in route.barriers where b.line.count >= 2 {
            let profile = Self.barrierProfile(b.kind, height: b.heightMetres), kind = Self.barrierSurface(b.kind)
            for i in 0..<(b.line.count - 1) {
                let a = b.line[i], c = b.line[i + 1]
                let d = Vec2(c.x - a.x, c.z - a.z)
                guard simd_length(d) > 1e-3 else { continue }
                let u = simd_normalize(d)
                sweep(kind, profile, from: a, to: c, lateral: Vec3(-u.y, 0, u.x))
            }
        }
    }
}
