// Owner: gameplay-engineer. Pure planning for T-135: which T-134 building type fits each OSM footprint, where it
// stands and which way it faces. No RealityKit here, so it is unit-testable and deterministic (variety is seeded
// from the footprint id, never from the system generator or `hashValue`).
import CoreContracts
import simd

enum BuildingType: Int, CaseIterable, Sendable {
    case semi, terrace, retail, industrial, flats

    /// File stem in `Resources/Buildings` (`bld_<stem>_lod<N>.usdz`).
    var stem: String {
        switch self {
        case .semi: "semi"
        case .terrace: "terrace"
        case .retail: "retail"
        case .industrial: "industrial"
        case .flats: "flats"
        }
    }

    /// Footprint of the shipped model (width along local X, depth along local Z) in metres, from buildings_manifest.json.
    var nominalWidth: Float { [10, 15, 30, 25, 20][rawValue] }
    var nominalDepth: Float { [8, 7, 20, 15, 12][rawValue] }
    /// Houses and flats take a separate roof from the kit; sheds have a flat roof built in.
    var roof: RoofKind? {
        switch self {
        case .semi, .terrace: .gabled
        case .flats: .hipped
        case .retail, .industrial: nil
        }
    }
}

enum RoofKind: Int, CaseIterable, Sendable {
    case gabled, hipped
    var stem: String { self == .gabled ? "gabled" : "hipped" }
    static let nominalWidth: Float = 12
    static let nominalDepth: Float = 8
    static let nominalRise: Float = 2.6
}

struct BuildingPlacement: Sendable, Equatable {
    var id: BuildingID
    var type: BuildingType
    /// Plan centre (x, z) in render space.
    var centre: SIMD2<Float>
    var baseY: Float
    /// Yaw about +Y that turns the model's front (+Z) towards the road.
    var yaw: Float
    var width: Float, depth: Float, height: Float
}

enum BuildingPlan {
    /// Footprints this much smaller than their bounding rectangle (L shapes, courtyards) keep the baked box.
    static let minRectangularity = 0.78
    static let minAreaM2 = 25.0
    static let maxAreaM2 = 4000.0
    static let roadSampleSpacing = 8.0
    static let roadCell = 40.0

    /// Stable 64-bit FNV-1a of the id, for seeded variety.
    static func seed(_ id: BuildingID) -> UInt64 {
        var h: UInt64 = 0xcbf29ce484222325
        for byte in id.rawValue.utf8 { h = (h ^ UInt64(byte)) &* 0x100000001b3 }
        return h
    }

    static func plan(_ route: RouteSectionData) -> [BuildingPlacement] {
        let roads = RoadIndex(route.roads)
        return route.buildings.compactMap { place($0, roads: roads) }
    }

    /// Chooses the type for a footprint of `area` m2 and the given long/short ratio. Order of rules:
    /// tagged shed or glass first, then size, with residential (semi) as the fallback.
    static func type(for b: BuildingData, area: Double, aspect: Double) -> BuildingType {
        let s = seed(b.id)
        switch b.facade {
        case "shed": return area >= 1200 ? .industrial : .retail
        case "glass": return .flats
        default: break
        }
        if area >= 1500 { return s % 2 == 0 ? .industrial : .retail }
        if area >= 600 { return .retail }
        if area >= 200 || (b.heightMetres >= 9 && area >= 120) { return .flats }
        if aspect >= 2.2 && area >= 110 { return .terrace }
        if aspect >= 1.8 && area >= 100 && s % 3 == 0 { return .terrace }
        return .semi
    }

    static func place(_ b: BuildingData, roads: RoadIndex) -> BuildingPlacement? {
        var fp = b.footprint
        if fp.count > 1, fp.first == fp.last { fp.removeLast() }
        guard fp.count >= 3, b.heightMetres > 0.5 else { return nil }
        let area = abs(PolygonTriangulator.signedArea(fp))
        guard area >= minAreaM2, area <= maxAreaM2 else { return nil }
        // Long axis of the longest edge, then the footprint's extent along and across it.
        var axis = Vec2(1, 0), longest = 0.0
        for i in 0..<fp.count {
            let e = fp[(i + 1) % fp.count] - fp[i]
            let l = simd_length(e)
            if l > longest { longest = l; axis = e / l }
        }
        guard longest > 1e-6 else { return nil }
        let across = Vec2(-axis.y, axis.x)
        var lo = Vec2(.infinity, .infinity), hi = Vec2(-.infinity, -.infinity)
        for p in fp {
            let q = Vec2(simd_dot(p, axis), simd_dot(p, across))
            lo = simd_min(lo, q); hi = simd_max(hi, q)
        }
        let w = hi.x - lo.x, d = hi.y - lo.y
        guard w > 1, d > 1, area / (w * d) >= minRectangularity else { return nil }
        let mid = axis * ((lo.x + hi.x) / 2) + across * ((lo.y + hi.y) / 2)
        // The long side is the model's X axis. Its front (+Z) looks along +-across, towards the nearest road.
        var front = across
        if let r = roads.nearest(to: mid), simd_dot(r - mid, across) < 0 { front = -across }
        let type = type(for: b, area: area, aspect: w / d)
        let wide = max(w, d)
        let yaw = atan2(front.x, front.y)    // front (x, z) = (sin yaw, cos yaw)
        return BuildingPlacement(id: b.id, type: type, centre: SIMD2<Float>(Float(mid.x), Float(mid.y)), baseY: Float(b.baseHeight),
                                 yaw: Float(yaw), width: Float(wide), depth: Float(min(w, d)), height: Float(b.heightMetres))
    }

    /// Instance transform (render space) for the building model: scaled so its footprint matches the OSM rectangle.
    /// Walls are 2 cm proud of the baked box underneath so the two never z-fight.
    static func modelTransform(_ p: BuildingPlacement) -> simd_float4x4 {
        transform(position: SIMD3(p.centre.x, p.baseY, p.centre.y), yaw: p.yaw,
                  scale: SIMD3((p.width + 0.04) / p.type.nominalWidth, (p.height + 0.03) / modelHeight(p.type),
                               (p.depth + 0.04) / p.type.nominalDepth))
    }

    /// Roof-kit instance sitting on the eaves: scaled to the footprint, rise scaled with the shorter span.
    static func roofTransform(_ p: BuildingPlacement) -> simd_float4x4 {
        let sx = (p.width + 0.1) / RoofKind.nominalWidth, sz = (p.depth + 0.1) / RoofKind.nominalDepth
        let rise = min(max(min(sx, sz), 0.7), 1.5)
        return transform(position: SIMD3(p.centre.x, p.baseY + p.height + 0.03, p.centre.y), yaw: p.yaw, scale: SIMD3(sx, rise, sz))
    }

    /// Wall height of the shipped model, metres (manifest).
    static func modelHeight(_ t: BuildingType) -> Float { [5.2, 5.3, 6.0, 8.0, 12.0][t.rawValue] }

    static func transform(position: SIMD3<Float>, yaw: Float, scale: SIMD3<Float>) -> simd_float4x4 {
        let c = cos(yaw), s = sin(yaw)
        return simd_float4x4(columns: (SIMD4(c * scale.x, 0, -s * scale.x, 0), SIMD4(0, scale.y, 0, 0),
                                       SIMD4(s * scale.z, 0, c * scale.z, 0), SIMD4(position.x, position.y, position.z, 1)))
    }

    /// Centre-line samples of every road bucketed in a coarse grid, so a building finds its street quickly.
    struct RoadIndex {
        private var cells: [Int64: [Vec2]] = [:]
        init(_ roads: [RoadData]) {
            for road in roads {
                for (a, b) in zip(road.centreline, road.centreline.dropFirst()) {
                    let pa = Vec2(a.x, a.z), pb = Vec2(b.x, b.z)
                    let n = max(1, Int((simd_length(pb - pa) / BuildingPlan.roadSampleSpacing).rounded(.up)))
                    for k in 0...n { add(pa + (pb - pa) * (Double(k) / Double(n))) }
                }
            }
        }
        private static func key(_ cx: Int, _ cz: Int) -> Int64 { Int64(cx) << 32 ^ Int64(cz & 0xffffffff) }
        private static func cell(_ p: Vec2) -> (Int, Int) { (Int((p.x / roadCell).rounded(.down)), Int((p.y / roadCell).rounded(.down))) }
        private mutating func add(_ p: Vec2) { let c = Self.cell(p); cells[Self.key(c.0, c.1), default: []].append(p) }
        /// Nearest sample within about two cells, else nil.
        func nearest(to p: Vec2) -> Vec2? {
            let c = Self.cell(p)
            var best: Vec2?, bestD = Double.infinity
            for dx in -2...2 { for dz in -2...2 {
                for q in cells[Self.key(c.0 + dx, c.1 + dz)] ?? [] {
                    let d = simd_length_squared(q - p)
                    if d < bestD { bestD = d; best = q }
                }
            } }
            return best
        }
    }
}
