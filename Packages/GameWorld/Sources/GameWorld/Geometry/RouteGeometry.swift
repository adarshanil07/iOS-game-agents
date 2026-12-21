// Owner: gameplay-engineer. Turns a `RouteSectionData` into merged, tiled batches (pure Swift).
import CoreContracts
import simd

struct RouteGeometry: Sendable {
    var sink = TileSink()
    /// False when the build was cancelled part way: the geometry is partial and must be thrown away.
    var isComplete = true
    /// Island holes of junction surfaces that found no bridge (T-116; a test proves it is 0 on r1s1).
    var unbridgedIslands = 0
    var counts = Counts()
    /// Signs and cameras that are placed as USDZ models by the scene, not merged into tiles.
    var placements: [Placement] = []
    var trenches: [Trench] = []
    /// Slab thickness from the route's decks, by road; piers come from the data when it has any.
    var deckThickness: [RoadID: Double] = [:]
    var usesDataPiers = false
    var terrain: TerrainData?
    var clipper = JunctionClipper()

    /// A model to instance: `asset` is a WorldAssets USDZ name without extension.
    struct Placement: Sendable {
        enum Kind: Sendable { case sign, fixedCamera, mobileVan }
        var kind: Kind
        var asset: String
        var position: Vec3
        var yaw: Double
        var camera: CameraID?
    }

    /// A tunnel or underpass cut: the ground is opened over `ribbon` +- `halfWidth` and walls line the cut.
    struct Trench {
        var ribbon: RoadRibbon
        var halfWidth: Double

        /// The opening in plan, one convex counter-clockwise polygon per ribbon segment, on the wall base vertices.
        func strips() -> [Strip] {
            (0..<(ribbon.points.count - 1)).flatMap { i -> [Strip] in
                func p(_ k: Int, _ o: Double) -> Vec2 { let e = ribbon.edge(k, o); return Vec2(e.x, e.z) }
                var c = [p(i, -halfWidth), p(i + 1, -halfWidth), p(i + 1, halfWidth), p(i, halfWidth)]
                if PolygonTriangulator.signedArea(c) < 0 { c.reverse() }
                return Self.convexPieces(c)
            }
        }

        /// A counter-clockwise quad as convex strips. A concave quad is split from its reflex vertex to the opposite
        /// corner (the only diagonal that stays inside); a bow-tie (self-crossing) becomes its two triangles.
        static func convexPieces(_ c: [Vec2]) -> [Strip] {
            func cross(_ a: Vec2, _ b: Vec2, _ d: Vec2) -> Double { (b.x - a.x) * (d.y - a.y) - (b.y - a.y) * (d.x - a.x) }
            let turns = (0..<4).map { cross(c[$0], c[($0 + 1) % 4], c[($0 + 2) % 4]) } // turn at vertex k+1
            if turns.allSatisfy({ $0 >= -1e-9 }) { return [Strip(corners: c)].filter { $0.area > 1e-9 } }
            // Bow-tie: edges 0-1 and 2-3, or 1-2 and 3-0, cross.
            func crosses(_ a: Vec2, _ b: Vec2, _ p: Vec2, _ q: Vec2) -> Bool {
                cross(a, b, p) * cross(a, b, q) < 0 && cross(p, q, a) * cross(p, q, b) < 0
            }
            func meet(_ a: Vec2, _ b: Vec2, _ p: Vec2, _ q: Vec2) -> Vec2 {
                let da = cross(p, q, a), db = cross(p, q, b)
                return a + (b - a) * (da / (da - db))
            }
            if crosses(c[0], c[1], c[2], c[3]) {
                let x = meet(c[0], c[1], c[2], c[3])
                return [Strip(corners: [c[0], x, c[3]]), Strip(corners: [x, c[1], c[2]])].filter { $0.area > 1e-9 }
            }
            if crosses(c[1], c[2], c[3], c[0]) {
                let x = meet(c[1], c[2], c[3], c[0])
                return [Strip(corners: [c[0], c[1], x]), Strip(corners: [x, c[2], c[3]])].filter { $0.area > 1e-9 }
            }
            // Concave: reflex vertex is the one with a negative turn.
            guard let k = turns.firstIndex(where: { $0 < -1e-9 }) else { return [Strip(corners: c)] }
            let r = (k + 1) % 4
            let (v0, v1, v2, v3) = (c[r], c[(r + 1) % 4], c[(r + 2) % 4], c[(r + 3) % 4])
            return [Strip(corners: [v0, v1, v2]), Strip(corners: [v0, v2, v3])].filter { $0.area > 1e-9 }
        }
    }

    /// A trench opening piece with its plan bounding box.
    struct Strip {
        let corners: [Vec2]
        let lo: Vec2, hi: Vec2
        var area: Double { PolygonTriangulator.signedArea(corners) }
        init(corners raw: [Vec2]) {
            let corners = PolygonTriangulator.signedArea(raw) < 0 ? Array(raw.reversed()) : raw // counter-clockwise
            self.corners = corners
            lo = corners.dropFirst().reduce(corners[0]) { simd_min($0, $1) }
            hi = corners.dropFirst().reduce(corners[0]) { simd_max($0, $1) }
        }
    }

    struct Counts: Sendable {
        var roads = 0, buildings = 0, fascias = 0, signs = 0, cameras = 0, props = 0, piers = 0
    }

    static let up = Vec3(0, 1, 0)
    static let lineWidth = 0.12
    static let kerbHeight = 0.15
    static let kerbWidth = 0.25
    static let groundY = -0.15
    /// Lines sit this far above their own road surface (z-fighting margin at 900 m with a 0.3 m near plane).
    static let lineLift = 0.05
    static let trenchFloorMetres = 0.9
    /// Ground cells per tile side where a trench crosses the tile.
    static let groundGrid = 32

    /// Overlapping roads would share a plane at junctions; each role gets its own tiny height step.
    static func surfaceLift(_ road: RoadData) -> Double {
        guard road.structure == .ground else { return 0 }
        switch road.role {
        case .route, .opposing: return 0
        case .junction: return -0.01
        case .sideRoad: return -0.02
        case .scenery: return -0.03
        }
    }

    init(route: RouteSectionData) {
        deckThickness = Self.deckThicknesses(route)
        usesDataPiers = !route.structures.piers.isEmpty
        terrain = route.terrain
        let ribbons = Self.joinedRibbons(route.roads)
        for (i, road) in route.roads.enumerated() {
            if Task.isCancelled { isComplete = false; return }
            guard let ribbon = ribbons[i], !road.lanes.isEmpty, Self.isLowSurface(road) else { continue }
            clipper.add(owner: i, priority: Self.priority(road, index: i), ribbon: ribbon, halfWidth: road.lanes.reduce(0) { $0 + $1.widthMetres } / 2)
        }
        for (i, road) in route.roads.enumerated() {
            // A cancelled load stops here with a partial result; RunSession.load checks cancellation right after the build.
            if Task.isCancelled { isComplete = false; return }
            addRoad(road, index: i, ribbon: ribbons[i])
        }
        for add in Self.laneAdds(route.roads) {
            guard let narrow = ribbons[add.narrow], let wide = ribbons[add.wide] else { continue }
            addStepKerbs(narrow: route.roads[add.narrow], wide: route.roads[add.wide], wideIndex: add.wide, narrowRibbon: narrow, wideRibbon: wide)
        }
        addJunctionSurfaces(route)
        addFreeBarriers(route)
        addStructures(route)
        for b in route.buildings { addBuilding(b) }
        // Duplicate building ids in the data keep the first; they must never trap.
        let byBuilding = Dictionary(route.buildings.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for slot in route.shopSlots { addFascia(slot, building: slot.building.flatMap { byBuilding[$0] }) }
        for s in route.signs { addSign(s) }
        let roadsByID = Dictionary(route.roads.map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        for c in route.cameras { addCamera(c, roads: roadsByID) }
        for p in route.props { addProp(p) }
        addGround(route)
    }

    // MARK: Roads

    /// Ground-level carriageway (not a flyover, tunnel or underpass): the roads whose kerbs and lines can collide.
    static func isLowSurface(_ road: RoadData) -> Bool {
        guard road.structure == .ground || road.structure == .bridge else { return false }
        return !(road.structure == .bridge && (road.centreline.map(\.y).max() ?? 0) > 1.0)
    }

    /// A tunnel or underpass road: its walls are mitred with the next trench road so the two wall ends meet.
    static func isTrench(_ road: RoadData) -> Bool { road.structure == .tunnel || road.structure == .underpass }

    /// Who keeps a lane line where two surfaces overlap: lower wins. Flyovers never lose theirs.
    static func priority(_ road: RoadData, index: Int) -> Int {
        let rank = switch road.role {
        case .route, .opposing: 0
        case .junction: 1
        case .sideRoad: 2
        case .scenery: 3
        }
        return rank * 1_000_000 + index
    }

    private static func lifted(_ road: RoadData) -> [Vec3] {
        let lift = surfaceLift(road)
        return road.centreline.map { $0 + Vec3(0, lift, 0) }
    }

    /// One ribbon per road. A ground road whose end meets another's start (a roundabout ring, a split road) is mitred
    /// with it so the two share an edge; reversed twins and sharp turns are left alone.
    static func joinedRibbons(_ roads: [RoadData]) -> [RoadRibbon?] { joins(roads).ribbons }

    /// Lane adds on the carriageway: `narrow` ends where the wider `wide` begins (same role, no taper in the data).
    static func laneAdds(_ roads: [RoadData]) -> [(narrow: Int, wide: Int)] {
        let j = joins(roads)
        return roads.indices.compactMap { b in
            guard let a = j.predecessor[b], roads[b].laneWidthMetres > roads[a].laneWidthMetres + 0.5 else { return nil }
            return (a, b)
        }
    }

    private static func joins(_ roads: [RoadData]) -> (ribbons: [RoadRibbon?], predecessor: [Int?]) {
        // A tapered road has an extra ribbon point, but the plain ribbons are used only for directions at the ends.
        let plain = roads.map { RoadRibbon(centreline: lifted($0)) }
        var previous = [Vec2?](repeating: nil, count: roads.count), next = previous
        var predecessor = [Int?](repeating: nil, count: roads.count)
        // `a` ends at its lane width; `b` starts at its widest drivable edges, so a lane drop's taper joins its wider road.
        func endWidth(_ r: RoadData) -> Double { r.laneWidthMetres }
        func startWidth(_ r: RoadData) -> Double {
            let e = r.drivableEdges(atDistance: 0)
            return e.right - e.left
        }
        /// A lane add (the next carriageway section is wider) is mitred too, so the step sits on one straight line.
        func widthsMeet(_ a: RoadData, _ b: RoadData) -> Bool {
            if abs(endWidth(a) - startWidth(b)) < 0.5 { return true }
            let carriageway = (a.role == .route && b.role == .route) || (a.role == .opposing && b.role == .opposing)
            return carriageway && startWidth(b) > endWidth(a)
        }
        for a in roads.indices {
            guard let ra = plain[a], isLowSurface(roads[a]) || isTrench(roads[a]) else { continue }
            // Same width first; a lane-add candidate (wider next road) only when there is no same-width successor.
            var best = 0.3, pick: Int?, bestAdd = 0.3, pickAdd: Int?
            for b in roads.indices where b != a && previous[b] == nil { // one-to-one: a road already claimed keeps its first predecessor
                let sameKind = isTrench(roads[a]) ? isTrench(roads[b]) && roads[a].role == roads[b].role : isLowSurface(roads[b])
                guard let rb = plain[b], sameKind, widthsMeet(roads[a], roads[b]),
                      let e = ra.points.last, let s = rb.points.first,
                      simd_length(Vec2(e.x - s.x, e.z - s.z)) < 0.5, abs(e.y - s.y) < 0.5 else { continue }
                let dot = simd_dot(ra.endDirection, rb.startDirection)
                if abs(endWidth(roads[a]) - startWidth(roads[b])) < 0.5 {
                    if dot > best { best = dot; pick = b }
                } else if dot > bestAdd { bestAdd = dot; pickAdd = b }
            }
            pick = pick ?? pickAdd
            if let b = pick, let rb = plain[b] { next[a] = rb.startDirection; previous[b] = ra.endDirection; predecessor[b] = a }
        }
        let ribbons = roads.indices.map {
            RoadRibbon(centreline: lifted(roads[$0]), previous: previous[$0], next: next[$0],
                       width: roads[$0].laneWidthMetres, taper: roads[$0].startTaper)
        }
        return (ribbons, predecessor)
    }

    private mutating func addRoad(_ road: RoadData, index: Int, ribbon: RoadRibbon?) {
        guard let ribbon, !road.lanes.isEmpty else { return }
        counts.roads += 1
        let total = road.lanes.reduce(0) { $0 + $1.widthMetres }
        let left = -total / 2, right = total / 2
        let lo = ribbon.leftOffset, ro = ribbon.rightOffset
        let elevated = road.structure == .bridge && (road.centreline.map(\.y).max() ?? 0) > 1.0
        let n = ribbon.points.count
        let edges = road.edges
        // A deck's slab reaches out under its edge bands; the lowest band edge is the slab's skirt top.
        let extL = elevated ? (edges?.left.totalWidthMetres ?? 0) : 0, extR = elevated ? (edges?.right.totalWidthMetres ?? 0) : 0
        let skirtL = edges?.left.bands.last?.heightMetres ?? 0, skirtR = edges?.right.bands.last?.heightMetres ?? 0

        for i in 0..<(n - 1) {
            sink.quad(.asphalt, ribbon.edge(i, lo[i]), ribbon.edge(i + 1, lo[i + 1]), ribbon.edge(i + 1, ro[i + 1]), ribbon.edge(i, ro[i]), facing: Self.up)
            if elevated {
                // Deck slab underside and edge faces (the data's thickness, else 0.6 m); a road with edge data gets its
                // parapet from the barrier, one without keeps the M1 parapet.
                let t = deckThickness[road.id] ?? 0.6
                let slabL = [lo[i] - extL, lo[i + 1] - extL], slabR = [ro[i] + extR, ro[i + 1] + extR]
                sink.quad(.concrete, ribbon.edge(i, slabL[0], lift: -t), ribbon.edge(i + 1, slabL[1], lift: -t), ribbon.edge(i + 1, slabR[1], lift: -t), ribbon.edge(i, slabR[0], lift: -t), facing: -Self.up)
                for (offs, sign, top) in [(slabL, -1.0, max(skirtL, 0)), (slabR, 1.0, max(skirtR, 0))] {
                    let out = Vec3(ribbon.right[i].x * sign, 0, ribbon.right[i].z * sign)
                    if edges != nil {
                        sink.quad(.concrete, ribbon.edge(i, offs[0], lift: -t), ribbon.edge(i + 1, offs[1], lift: -t), ribbon.edge(i + 1, offs[1], lift: top), ribbon.edge(i, offs[0], lift: top), facing: out)
                        continue
                    }
                    let o = offs[0], p = offs[1]
                    let o2 = o + sign * 0.2, p2 = p + sign * 0.2
                    sink.quad(.concrete, ribbon.edge(i, o2, lift: -t), ribbon.edge(i + 1, p2, lift: -t), ribbon.edge(i + 1, p2, lift: 0.9), ribbon.edge(i, o2, lift: 0.9), facing: out)
                    sink.quad(.concrete, ribbon.edge(i, o, lift: 0.9), ribbon.edge(i + 1, p, lift: 0.9), ribbon.edge(i + 1, p2, lift: 0.9), ribbon.edge(i, o2, lift: 0.9), facing: Self.up)
                    sink.quad(.concrete, ribbon.edge(i, o, lift: 0), ribbon.edge(i + 1, p, lift: 0), ribbon.edge(i + 1, p, lift: 0.9), ribbon.edge(i, o, lift: 0.9), facing: -out)
                }
            }
        }
        // (The M1 code called this once per segment, so every kerb was emitted n-1 times; once is enough.)
        if edges == nil, !elevated, road.structure == .ground || road.structure == .bridge { addKerbs(road, index, ribbon) }
        if let edges, road.structure == .ground || road.structure == .bridge || elevated {
            addEdgeBands(road, index, ribbon, edges: edges, elevated: elevated)
        }
        if road.structure == .tunnel || road.structure == .underpass {
            addTrench(ribbon, left: left, right: right)
        }
        addLaneLines(road, index, ribbon, left: left)
        if elevated, !usesDataPiers { addPiers(ribbon, width: total) }
    }

    /// Kerbs follow the drivable edge at each end of a segment, so a taper's kerb runs at an angle.
    private mutating func addKerbs(_ road: RoadData, _ index: Int, _ ribbon: RoadRibbon) {
        let h = Self.kerbHeight, w = Self.kerbWidth
        for (enabled, offs, sign) in [(road.kerbs.left, ribbon.leftOffset, -1.0), (road.kerbs.right, ribbon.rightOffset, 1.0)] where enabled {
            for i in 0..<(ribbon.points.count - 1) {
                let oa = offs[i], ob = offs[i + 1], d = sign * w
                let rOut = Vec3(ribbon.right[i].x * sign, 0, ribbon.right[i].z * sign)
                for (t0, t1) in clipper.visibleRuns(owner: index, ribbon: ribbon, segment: i, 0, 1, offset: oa + d / 2, endOffset: ob + d / 2) {
                    /// Point at fraction `t` of the segment, `inner` (0) or `outer` (1) side of the kerb.
                    func e(_ t: Double, _ outer: Double, _ lift: Double = 0) -> Vec3 {
                        let a = ribbon.edge(i, oa + d * outer, lift: lift), b = ribbon.edge(i + 1, ob + d * outer, lift: lift)
                        return a + (b - a) * t
                    }
                    sink.quad(.kerb, e(t0, 0, h), e(t1, 0, h), e(t1, 1, h), e(t0, 1, h), facing: Self.up)
                    sink.quad(.kerb, e(t0, 0), e(t1, 0), e(t1, 0, h), e(t0, 0, h), facing: -rOut)
                    sink.quad(.kerb, e(t0, 1), e(t1, 1), e(t1, 1, h), e(t0, 1, h), facing: rOut)
                }
            }
        }
    }

    /// Where a lane is added the carriageway steps out in one straight line. A kerb runs along that step, behind the
    /// wide road's first edge, joining the narrow road's kerb to the wide road's kerb.
    private mutating func addStepKerbs(narrow: RoadData, wide: RoadData, wideIndex: Int, narrowRibbon: RoadRibbon, wideRibbon: RoadRibbon) {
        let h = Self.kerbHeight, w = Self.kerbWidth
        let last = narrowRibbon.points.count - 1
        let r = wideRibbon.right[0]
        let fwd = simd_normalize(Vec3(r.z, 0, -r.x))
        for (enabled, narrowOffset, wideOffset, sign) in [(narrow.kerbs.left && wide.kerbs.left, narrowRibbon.leftOffset[last], wideRibbon.leftOffset[0], -1.0),
                                                           (narrow.kerbs.right && wide.kerbs.right, narrowRibbon.rightOffset[last], wideRibbon.rightOffset[0], 1.0)] where enabled {
            guard abs(wideOffset) > abs(narrowOffset) + 0.05 else { continue }
            let d = sign * w
            /// Corner at lateral `o` (road's edge to its outer kerb face), `back` metres behind the step line, `lift` high.
            func p(_ o: Double, _ back: Double, _ lift: Double) -> Vec3 { wideRibbon.edge(0, o, lift: lift) - fwd * back }
            let mid = p((narrowOffset + wideOffset) / 2, 0, 0)
            if clipper.covers(x: mid.x, z: mid.z, y: mid.y, excluding: wideIndex) { continue }
            let o0 = narrowOffset + d, o1 = wideOffset + d
            sink.quad(.kerb, p(o0, w, h), p(o1, w, h), p(o1, 0, h), p(o0, 0, h), facing: Self.up)
            sink.quad(.kerb, p(o0, w, 0), p(o1, w, 0), p(o1, w, h), p(o0, w, h), facing: -fwd)
            sink.quad(.kerb, p(o0, 0, 0), p(o1, 0, 0), p(o1, 0, h), p(o0, 0, h), facing: fwd)
        }
    }

    private mutating func addLaneLines(_ road: RoadData, _ index: Int, _ ribbon: RoadRibbon, left: Double) {
        var offset = left
        let priority = Self.isLowSurface(road) ? Self.priority(road, index: index) : -1
        for (laneIndex, lane) in road.lanes.enumerated() {
            offset += lane.widthMetres
            guard laneIndex < road.lanes.count - 1 || lane.rightLine == "solid" else { continue }
            let lift = Self.lineLift, hw = Self.lineWidth / 2
            let isEdge = ribbon.hasTaper && laneIndex == road.lanes.count - 1
            switch lane.rightLine {
            case "solid":
                for i in 0..<(ribbon.points.count - 1) {
                    // The solid line on the right edge follows the drivable edge (it angles in along a taper).
                    emitLine(index, priority, ribbon, i, 0, 1, isEdge ? ribbon.rightOffset[i] : offset, isEdge ? ribbon.rightOffset[i + 1] : offset, hw, lift)
                }
            case "dashed":
                let dash = 3.0, period = 12.0
                for i in 0..<(ribbon.points.count - 1) {
                    let s0 = ribbon.arc[i], s1 = ribbon.arc[i + 1], seg = s1 - s0
                    guard seg > 1e-6 else { continue }
                    var k = (s0 / period).rounded(.down)
                    while k * period < s1 {
                        let a = max(k * period, s0), b = min(k * period + dash, s1)
                        if b > a { emitLine(index, priority, ribbon, i, (a - s0) / seg, (b - s0) / seg, isEdge ? ribbon.rightOffset[i] : offset, isEdge ? ribbon.rightOffset[i + 1] : offset, hw, lift) }
                        k += 1
                    }
                }
            default: break
            }
        }
    }

    private mutating func emitLine(_ owner: Int, _ priority: Int, _ r: RoadRibbon, _ i: Int, _ t0: Double, _ t1: Double, _ offset: Double, _ endOffset: Double, _ hw: Double, _ lift: Double) {
        for (a, b) in clipper.visibleRuns(owner: owner, priority: priority, ribbon: r, segment: i, t0, t1, offset: offset, endOffset: endOffset) {
            func p(_ t: Double, _ side: Double) -> Vec3 {
                let u = r.edge(i, offset + side, lift: lift), v = r.edge(i + 1, endOffset + side, lift: lift)
                return u + (v - u) * t
            }
            sink.quad(.lineWhite, p(a, -hw), p(b, -hw), p(b, hw), p(a, hw), facing: Self.up)
        }
    }

    private mutating func addPiers(_ ribbon: RoadRibbon, width: Double) {
        let spacing = 25.0
        var s = spacing / 2
        var i = 0
        while s < ribbon.length {
            while i < ribbon.arc.count - 2, ribbon.arc[i + 1] < s { i += 1 }
            let seg = ribbon.arc[i + 1] - ribbon.arc[i]
            let t = seg > 0 ? (s - ribbon.arc[i]) / seg : 0
            let c = ribbon.edge(i, t: t, 0)
            if c.y > 1.5 {
                let d = ribbon.points[i + 1] - ribbon.points[i]
                let yaw = atan2(-d.x, -d.z)
                sink.box(.concrete, base: Vec3(c.x, 0, c.z), size: Vec3(1.2, c.y - 0.6, max(width * 0.3, 2)), yaw: yaw)
                counts.piers += 1
            }
            s += spacing
        }
    }

    // MARK: Buildings, fascias, signs, props

    private mutating func addBuilding(_ b: BuildingData) {
        var fp = b.footprint
        if fp.count > 1, fp.first == fp.last { fp.removeLast() }
        guard fp.count >= 3, b.heightMetres > 0.5 else { return }
        counts.buildings += 1
        let kind: SurfaceKind = switch b.facade {
        case "brick": .wallBrick
        case "shed": .wallShed
        case "glass": .wallGlass
        default: .wallRender
        }
        let y0 = b.baseHeight, y1 = b.baseHeight + b.heightMetres
        let centroid = fp.reduce(Vec2.zero, +) / Double(fp.count)
        for i in 0..<fp.count {
            let a = fp[i], c = fp[(i + 1) % fp.count]
            let mid = (a + c) / 2
            let out = Vec3(mid.x - centroid.x, 0, mid.y - centroid.y)
            sink.quad(kind, Vec3(a.x, y0, a.y), Vec3(c.x, y0, c.y), Vec3(c.x, y1, c.y), Vec3(a.x, y1, a.y), facing: out)
        }
        let tris = PolygonTriangulator.triangulate(fp)
        for t in stride(from: 0, to: tris.count, by: 3) {
            let p = (0..<3).map { Vec3(fp[tris[t + $0]].x, y1, fp[tris[t + $0]].y) }
            sink.triangle(.roof, p[0], p[1], p[2], facing: Self.up)
        }
    }

    private mutating func addFascia(_ slot: ShopSlotData, building: BuildingData?) {
        let a = slot.frontage.a, b = slot.frontage.b
        let d = Vec3(b.x - a.x, 0, b.z - a.z)
        let len = simd_length(d)
        guard len > 0.3 else { return }
        let dir = d / len
        var normal = Vec3(dir.z, 0, -dir.x)
        if let fp = building?.footprint, !fp.isEmpty {
            let c = fp.reduce(Vec2.zero, +) / Double(fp.count)
            let mid = (a + b) / 2
            if simd_dot(normal, Vec3(mid.x - c.x, 0, mid.z - c.y)) < 0 { normal = -normal }
        }
        let kind: SurfaceKind = switch slot.category {
        case "supermarket", "international grocery": .fasciaSupermarket
        case "petrol station": .fasciaPetrol
        case "food hall", "fried chicken takeaway", "Turkish-style takeaway", "fish and chip shop", "bar and restaurant", "bar", "pub": .fasciaFood
        default: .fasciaGeneric
        }
        let mid = (a + b) / 2 + normal * 0.25
        // Long dimension along the frontage: box x = frontage direction, so yaw rotates +X onto `dir`.
        let yaw = atan2(-dir.z, dir.x)
        sink.box(kind, base: Vec3(mid.x, 3.0, mid.z), size: Vec3(max(len, 1.5), 1.0, 0.5), yaw: yaw)
        counts.fascias += 1
    }

    private mutating func addSign(_ s: SignData) {
        let asset: String? = switch s.kind {
        case .speedLimit:
            s.value.flatMap { [20, 30, 40, 50, 60].contains($0) ? "sign_speed_\($0)" : nil } ?? "sign_national_limit"
        case .cameraWarning: "sign_camera_ahead"
        default: nil
        }
        guard let asset else { return }
        placements.append(Placement(kind: .sign, asset: asset, position: s.pose.position, yaw: s.pose.yaw, camera: nil))
        counts.signs += 1
    }

    private mutating func addCamera(_ c: CameraData, roads: [RoadID: RoadData]) {
        let p = c.position
        let yaw = Self.roadYaw(near: p, road: roads[c.enforcesRoad])
        switch c.type {
        case .mobileVan:
            // The scene shows only the vans the run picked (see `RunSession`).
            placements.append(Placement(kind: .mobileVan, asset: "van_speedcamera", position: Vec3(p.x, 0, p.z), yaw: yaw, camera: c.id))
        default:
            // Fixed cameras face back down the road at approaching traffic (travel direction + 180 degrees).
            placements.append(Placement(kind: .fixedCamera, asset: "camera_fixed_yellow", position: Vec3(p.x, 0, p.z),
                                        yaw: yaw + .pi, camera: c.id))
        }
        counts.cameras += 1
    }

    /// Yaw of the travel direction of the road segment nearest `p` (0 if unknown).
    static func roadYaw(near p: Vec3, road: RoadData?) -> Double {
        guard let line = road?.centreline, line.count >= 2 else { return 0 }
        var best = Double.infinity, yaw = 0.0
        for i in 0..<(line.count - 1) {
            let a = line[i], b = line[i + 1]
            let d = Vec2(b.x - a.x, b.z - a.z)
            let len2 = simd_dot(d, d)
            guard len2 > 1e-9 else { continue }
            let t = min(max(simd_dot(Vec2(p.x - a.x, p.z - a.z), d) / len2, 0), 1)
            let q = Vec2(a.x + d.x * t - p.x, a.z + d.y * t - p.z)
            let dist = simd_dot(q, q)
            if dist < best { best = dist; yaw = atan2(-d.x, -d.y) }
        }
        return yaw
    }

    /// Each prop kind gets its own simple shape and colour (no assets): bollards are a row of white posts, the
    /// road-closed barrier is two red rails on legs, roadworks are an amber fence panel with a cone at each end.
    /// Unknown kinds stay an orange box of the data's size.
    private mutating func addProp(_ p: PropData) {
        let length = max(p.size.x, 0.2), height = max(p.size.y, 0.2), depth = max(p.size.z, 0.2)
        let base = p.pose.position, yaw = p.pose.yaw
        /// A point `a` metres along the prop's length axis.
        func along(_ a: Double, _ lift: Double = 0) -> Vec3 {
            Vec3(base.x + a * cos(yaw), base.y + lift, base.z - a * sin(yaw))
        }
        switch p.kind {
        case "block.bollards":
            let posts = max(2, Int((length / 1.6).rounded()) + 1)
            for i in 0..<posts {
                let a = -length / 2 + length * Double(i) / Double(posts - 1)
                sink.box(.propBollard, base: along(a), size: Vec3(0.25, min(height, 0.9), 0.25), yaw: yaw)
            }
        case "block.roadClosedBarrier":
            let top = min(height, 1.1)
            for a in [-length / 2 + 0.15, length / 2 - 0.15] {
                sink.box(.pole, base: along(a), size: Vec3(0.12, top, 0.12), yaw: yaw)
            }
            for lift in [top * 0.45, top * 0.85] {
                sink.box(.propBarrier, base: along(0, lift - 0.12), size: Vec3(length, 0.24, 0.08), yaw: yaw)
            }
        case "block.roadworks":
            let panel = min(height, 1.0)
            for a in [-length / 2 + 0.15, length / 2 - 0.15] {
                sink.box(.pole, base: along(a), size: Vec3(0.1, panel, 0.1), yaw: yaw)
                sink.box(.propRoadworks, base: along(a * 1.02), size: Vec3(0.35, 0.6, 0.35), yaw: yaw)
            }
            sink.box(.propRoadworks, base: along(0, panel * 0.35), size: Vec3(length - 0.6, panel * 0.55, 0.06), yaw: yaw)
        default:
            sink.box(.prop, base: base, size: Vec3(length, height, depth), yaw: yaw)
        }
        counts.props += 1
    }

    // MARK: Trenches and ground

    /// Floor strips and retaining walls either side of a tunnel or underpass road.
    private mutating func addTrench(_ ribbon: RoadRibbon, left: Double, right: Double) {
        let floor = Self.trenchFloorMetres
        let top = Self.groundY
        trenches.append(Trench(ribbon: ribbon, halfWidth: right + floor))
        for i in 0..<(ribbon.points.count - 1) {
            for (o, sign) in [(left, -1.0), (right, 1.0)] {
                let o2 = o + sign * floor
                sink.quad(.concrete, ribbon.edge(i, o), ribbon.edge(i + 1, o), ribbon.edge(i + 1, o2), ribbon.edge(i, o2), facing: Self.up)
                let y0 = ribbon.points[i].y, y1 = ribbon.points[i + 1].y
                guard y0 < top - 0.01 || y1 < top - 0.01 else { continue }
                let inward = Vec3(-ribbon.right[i].x * sign, 0, -ribbon.right[i].z * sign)
                var a = ribbon.edge(i, o2), b = ribbon.edge(i + 1, o2)
                var c = b, d = a
                c.y = max(top, y1); d.y = max(top, y0)
                a.y = min(y0, top); b.y = min(y1, top)
                sink.quad(.concrete, a, b, c, d, facing: inward)
            }
        }
    }

    /// One ground quad per tile that has content. A tile that a trench crosses is cut into a grid; each grid cell
    /// keeps everything outside the trench footprint, clipped exactly to the wall base vertices (no gaps, no overlap).
    private mutating func addGround(_ route: RouteSectionData) {
        var strips: [Strip] = []
        for t in trenches { strips.append(contentsOf: t.strips()) }
        let tileKeys = Array(sink.tiles.keys)
        var byTile: [TileKey: [Strip]] = [:]
        for s in strips {
            let lo = TileSink.key(for: Vec3(s.lo.x, 0, s.lo.y)), hi = TileSink.key(for: Vec3(s.hi.x, 0, s.hi.y))
            for x in lo.x...hi.x { for z in lo.z...hi.z { byTile[TileKey(x: x, z: z), default: []].append(s) } }
        }
        let half = TileSink.tileSize / 2
        for key in tileKeys {
            let o = TileSink.origin(of: key)
            let sloped = Self.isSloped(terrain, tile: key)
            guard let local = byTile[key] else {
                if sloped { addGroundGrid(tile: key, strips: []) } else { addGroundQuad(centreX: o.x, centreZ: o.z, half: half) }
                continue
            }
            addGroundGrid(tile: key, strips: local)
        }
    }

    /// A tile cut into a grid (16 cells a side, 32 where the terrain slopes). A cell keeps everything outside the
    /// trench strips; where the terrain slopes each vertex takes its height from the grid.
    private mutating func addGroundGrid(tile key: TileKey, strips local: [Strip]) {
        let o = TileSink.origin(of: key), half = TileSink.tileSize / 2
        let sloped = Self.isSloped(terrain, tile: key)
        let n = sloped ? Self.terrainGroundGrid : Self.groundGrid, cell = TileSink.tileSize / Double(n)
        for gx in 0..<n {
            for gz in 0..<n {
                let x0 = o.x - half + Double(gx) * cell, z0 = o.z - half + Double(gz) * cell
                let touching = local.filter { $0.lo.x < x0 + cell && $0.hi.x > x0 && $0.lo.y < z0 + cell && $0.hi.y > z0 }
                if touching.isEmpty, !sloped { addGroundQuad(centreX: x0 + cell / 2, centreZ: z0 + cell / 2, half: cell / 2); continue }
                var pieces: [[Vec2]] = [[Vec2(x0, z0), Vec2(x0 + cell, z0), Vec2(x0 + cell, z0 + cell), Vec2(x0, z0 + cell)]]
                for s in touching { pieces = pieces.flatMap { Self.subtract(s.corners, from: $0) } }
                for p in pieces { addGroundPolygon(p, sloped: sloped) }
            }
        }
    }

    private mutating func addGroundQuad(centreX x: Double, centreZ z: Double, half h: Double) {
        let y = Self.groundY
        sink.quad(.ground, Vec3(x - h, y, z - h), Vec3(x + h, y, z - h), Vec3(x + h, y, z + h), Vec3(x - h, y, z + h), facing: Self.up)
    }

    /// A convex plan polygon as ground, fanned from its first vertex; heights from the terrain grid when `sloped`.
    private mutating func addGroundPolygon(_ p: [Vec2], sloped: Bool = false) {
        guard p.count >= 3 else { return }
        func v(_ q: Vec2) -> Vec3 { Vec3(q.x, Self.groundY + (sloped ? terrain?.height(atX: q.x, z: q.y) ?? 0 : 0), q.y) }
        for i in 1..<(p.count - 1) {
            sink.triangle(.ground, v(p[0]), v(p[i]), v(p[i + 1]), facing: Self.up)
        }
    }

    /// `polygon` minus the convex counter-clockwise `hole`, as convex pieces. Each hole edge splits off what lies outside it.
    static func subtract(_ hole: [Vec2], from polygon: [Vec2]) -> [[Vec2]] {
        var rest = polygon, out: [[Vec2]] = []
        for k in 0..<hole.count {
            let a = hole[k], b = hole[(k + 1) % hole.count]
            func side(_ p: Vec2) -> Double { (b.x - a.x) * (p.y - a.y) - (b.y - a.y) * (p.x - a.x) }
            let outside = clip(rest, side: side, keepNegative: true), inside = clip(rest, side: side, keepNegative: false)
            if outside.count >= 3, abs(PolygonTriangulator.signedArea(outside)) > 1e-6 { out.append(outside) }
            rest = inside
            if rest.count < 3 { return out }
        }
        return out
    }

    /// Sutherland-Hodgman against one line. The crossing point is computed from the endpoints in a fixed order, so
    /// two neighbouring cells get bit-identical vertices on their shared edge.
    private static func clip(_ poly: [Vec2], side: (Vec2) -> Double, keepNegative: Bool) -> [Vec2] {
        var out: [Vec2] = []
        for i in 0..<poly.count {
            let p = poly[i], q = poly[(i + 1) % poly.count]
            let sp = keepNegative ? -side(p) : side(p), sq = keepNegative ? -side(q) : side(q)
            if sp >= 0 { out.append(p) }
            if (sp > 0 && sq < 0) || (sp < 0 && sq > 0) {
                let (u, v) = (p.x, p.y) < (q.x, q.y) ? (p, q) : (q, p)
                let su = u == p ? sp : sq, sv = u == p ? sq : sp
                out.append(u + (v - u) * (su / (su - sv)))
            }
        }
        return out
    }

    /// Plan distance from `p` to the nearest point of a polyline.
    static func distance(from p: Vec2, to line: [Vec3]) -> Double {
        var best = Double.infinity
        for i in 0..<max(line.count - 1, 0) {
            let a = Vec2(line[i].x, line[i].z), d = Vec2(line[i + 1].x, line[i + 1].z) - a
            let len2 = simd_dot(d, d)
            let t = len2 > 1e-12 ? min(max(simd_dot(p - a, d) / len2, 0), 1) : 0
            best = min(best, simd_length(p - (a + d * t)))
        }
        return best
    }
}
