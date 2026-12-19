// Owner: gameplay-engineer. Turns a `RouteSectionData` into merged, tiled batches (pure Swift).
import CoreContracts
import simd

struct RouteGeometry: Sendable {
    var sink = TileSink()
    var counts = Counts()

    struct Counts: Sendable {
        var roads = 0, buildings = 0, fascias = 0, signs = 0, cameras = 0, props = 0, piers = 0
    }

    static let up = Vec3(0, 1, 0)
    static let lineWidth = 0.12
    static let kerbHeight = 0.15
    static let kerbWidth = 0.25
    static let groundY = -0.15

    init(route: RouteSectionData) {
        for road in route.roads { addRoad(road) }
        for b in route.buildings { addBuilding(b) }
        let byBuilding = Dictionary(uniqueKeysWithValues: route.buildings.map { ($0.id, $0) })
        for slot in route.shopSlots { addFascia(slot, building: slot.building.flatMap { byBuilding[$0] }) }
        for s in route.signs { addSign(s) }
        for c in route.cameras { addCamera(c) }
        for p in route.props { addProp(p) }
        addGround(route)
    }

    // MARK: Roads

    private mutating func addRoad(_ road: RoadData) {
        guard let ribbon = RoadRibbon(centreline: road.centreline), !road.lanes.isEmpty else { return }
        counts.roads += 1
        let total = road.lanes.reduce(0) { $0 + $1.widthMetres }
        let left = -total / 2, right = total / 2
        let elevated = road.structure == .bridge && (road.centreline.map(\.y).max() ?? 0) > 1.0
        let n = ribbon.points.count

        for i in 0..<(n - 1) {
            sink.quad(.asphalt, ribbon.edge(i, left), ribbon.edge(i + 1, left), ribbon.edge(i + 1, right), ribbon.edge(i, right), facing: Self.up)
            if elevated {
                // Deck slab underside and edge faces (0.6 m thick), plus parapets.
                let t = 0.6
                sink.quad(.concrete, ribbon.edge(i, left, lift: -t), ribbon.edge(i + 1, left, lift: -t), ribbon.edge(i + 1, right, lift: -t), ribbon.edge(i, right, lift: -t), facing: -Self.up)
                for (o, sign) in [(left, -1.0), (right, 1.0)] {
                    let o2 = o + sign * 0.2
                    sink.quad(.concrete, ribbon.edge(i, o2, lift: -t), ribbon.edge(i + 1, o2, lift: -t), ribbon.edge(i + 1, o2, lift: 0.9), ribbon.edge(i, o2, lift: 0.9), facing: Vec3(sign, 0, 0) * 1 + Vec3(ribbon.right[i].x * sign, 0, ribbon.right[i].z * sign))
                    sink.quad(.concrete, ribbon.edge(i, o, lift: 0.9), ribbon.edge(i + 1, o, lift: 0.9), ribbon.edge(i + 1, o2, lift: 0.9), ribbon.edge(i, o2, lift: 0.9), facing: Self.up)
                    sink.quad(.concrete, ribbon.edge(i, o, lift: 0), ribbon.edge(i + 1, o, lift: 0), ribbon.edge(i + 1, o, lift: 0.9), ribbon.edge(i, o, lift: 0.9), facing: Vec3(ribbon.right[i].x * -sign, 0, ribbon.right[i].z * -sign))
                }
            } else if road.structure == .ground || road.structure == .bridge {
                addKerbs(road, ribbon, left: left, right: right)
            }
        }
        addLaneLines(road, ribbon, left: left)
        if elevated { addPiers(ribbon, width: total) }
    }

    private mutating func addKerbs(_ road: RoadData, _ ribbon: RoadRibbon, left: Double, right: Double) {
        let h = Self.kerbHeight, w = Self.kerbWidth
        for (enabled, o, sign) in [(road.kerbs.left, left, -1.0), (road.kerbs.right, right, 1.0)] where enabled {
            let o2 = o + sign * w
            for i in 0..<(ribbon.points.count - 1) {
                let rOut = Vec3(ribbon.right[i].x * sign, 0, ribbon.right[i].z * sign)
                sink.quad(.kerb, ribbon.edge(i, o, lift: h), ribbon.edge(i + 1, o, lift: h), ribbon.edge(i + 1, o2, lift: h), ribbon.edge(i, o2, lift: h), facing: Self.up)
                sink.quad(.kerb, ribbon.edge(i, o), ribbon.edge(i + 1, o), ribbon.edge(i + 1, o, lift: h), ribbon.edge(i, o, lift: h), facing: -rOut)
                sink.quad(.kerb, ribbon.edge(i, o2), ribbon.edge(i + 1, o2), ribbon.edge(i + 1, o2, lift: h), ribbon.edge(i, o2, lift: h), facing: rOut)
            }
        }
    }

    private mutating func addLaneLines(_ road: RoadData, _ ribbon: RoadRibbon, left: Double) {
        var offset = left
        for (index, lane) in road.lanes.enumerated() {
            offset += lane.widthMetres
            guard index < road.lanes.count - 1 || lane.rightLine == "solid" else { continue }
            let lift = 0.03, hw = Self.lineWidth / 2
            switch lane.rightLine {
            case "solid":
                for i in 0..<(ribbon.points.count - 1) { emitLine(ribbon, i, 0, 1, offset, hw, lift) }
            case "dashed":
                let dash = 3.0, period = 12.0
                for i in 0..<(ribbon.points.count - 1) {
                    let s0 = ribbon.arc[i], s1 = ribbon.arc[i + 1], seg = s1 - s0
                    guard seg > 1e-6 else { continue }
                    var k = (s0 / period).rounded(.down)
                    while k * period < s1 {
                        let a = max(k * period, s0), b = min(k * period + dash, s1)
                        if b > a { emitLine(ribbon, i, (a - s0) / seg, (b - s0) / seg, offset, hw, lift) }
                        k += 1
                    }
                }
            default: break
            }
        }
    }

    private mutating func emitLine(_ r: RoadRibbon, _ i: Int, _ t0: Double, _ t1: Double, _ offset: Double, _ hw: Double, _ lift: Double) {
        sink.quad(.lineWhite, r.edge(i, t: t0, offset - hw, lift: lift), r.edge(i, t: t1, offset - hw, lift: lift),
                  r.edge(i, t: t1, offset + hw, lift: lift), r.edge(i, t: t0, offset + hw, lift: lift), facing: Self.up)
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
        let p = s.pose.position
        sink.box(.pole, base: p, size: Vec3(0.1, 2.4, 0.1), yaw: s.pose.yaw)
        sink.box(.signPlate, base: Vec3(p.x, p.y + 1.7, p.z), size: Vec3(0.75, 0.75, 0.05), yaw: s.pose.yaw + .pi)
        counts.signs += 1
    }

    private mutating func addCamera(_ c: CameraData) {
        let p = c.position
        sink.box(.pole, base: Vec3(p.x, 0, p.z), size: Vec3(0.2, max(p.y, 5), 0.2), yaw: 0)
        sink.box(.cameraBox, base: Vec3(p.x, max(p.y, 5), p.z), size: Vec3(0.5, 0.4, 1.0), yaw: 0)
        counts.cameras += 1
    }

    private mutating func addProp(_ p: PropData) {
        let size = Vec3(max(p.size.x, 0.2), max(p.size.y, 0.2), max(p.size.z, 0.2))
        sink.box(.prop, base: p.pose.position, size: size, yaw: p.pose.yaw)
        counts.props += 1
    }

    // MARK: Ground

    /// Ground quad per tile that has content, except tiles with underpasses or tunnels (the road is below ground there).
    private mutating func addGround(_ route: RouteSectionData) {
        var hidden = Set<TileKey>()
        for road in route.roads where road.structure == .tunnel || road.structure == .underpass {
            for p in road.centreline { hidden.insert(TileSink.key(for: p)) }
        }
        let half = TileSink.tileSize / 2
        for key in sink.tiles.keys where !hidden.contains(key) {
            let o = TileSink.origin(of: key)
            let y = Self.groundY
            sink.quad(.ground, Vec3(o.x - half, y, o.z - half), Vec3(o.x + half, y, o.z - half),
                      Vec3(o.x + half, y, o.z + half), Vec3(o.x - half, y, o.z + half), facing: Self.up)
        }
    }
}
