// Owner: gameplay-engineer.
import CoreContracts
import simd

/// What a merged mesh looks like. Kinds that are plain colours share ONE mesh part per tile (`paint`, a palette
/// texture with a pixel per kind); the others have their own material. One mesh part per (tile, slot).
enum SurfaceKind: Int, CaseIterable, Sendable {
    case ground, asphalt, lineWhite, kerb, concrete, pole, signPlate, cameraBox
    case wallRender, wallBrick, wallShed, wallGlass, roof
    case fasciaSupermarket, fasciaPetrol, fasciaFood, fasciaGeneric
    case prop, propBollard, propBarrier, propRoadworks
    /// The shared palette slot. Never passed to the sink directly; it is what the plain-colour kinds are stored as.
    case paint
    case steel

    /// Plain-colour kinds merged into the `paint` slot, in palette order.
    static let palette: [SurfaceKind] = [
        .pole, .signPlate, .cameraBox, .wallRender, .wallBrick, .wallShed, .wallGlass, .roof,
        .fasciaSupermarket, .fasciaPetrol, .fasciaFood, .fasciaGeneric, .steel, .lineWhite,
    ]

    /// The batch this kind is stored in.
    var slot: SurfaceKind { paletteIndex == nil ? self : .paint }

    var paletteIndex: Int? { Self.palette.firstIndex(of: self) }

    /// Texture coordinate that selects this kind's palette pixel (centre of the pixel; no mip-maps, so no bleed).
    var paletteUV: SIMD2<Float>? {
        paletteIndex.map { SIMD2((Float($0) + 0.5) / Float(Self.palette.count), 0.5) }
    }
}

struct TileKey: Hashable, Sendable { var x: Int; var z: Int }

/// Collects world-space faces into per-tile, per-material batches. Vertices are stored relative to the tile
/// centre so Float precision stays fine 5 km from the origin.
struct TileSink: Sendable {
    static let tileSize = 800.0
    private(set) var tiles: [TileKey: [SurfaceKind: MeshBatch]] = [:]

    static func key(for p: Vec3) -> TileKey {
        TileKey(x: Int((p.x / tileSize).rounded(.down)), z: Int((p.z / tileSize).rounded(.down)))
    }

    static func origin(of key: TileKey) -> Vec3 {
        Vec3((Double(key.x) + 0.5) * tileSize, 0, (Double(key.z) + 0.5) * tileSize)
    }

    var totalTriangles: Int { tiles.values.reduce(0) { $0 + $1.values.reduce(0) { $0 + $1.triangleCount } } }

    mutating func touch(_ key: TileKey) { if tiles[key] == nil { tiles[key] = [:] } }

    mutating func quad(_ kind: SurfaceKind, _ a: Vec3, _ b: Vec3, _ c: Vec3, _ d: Vec3, facing: Vec3) {
        let key = Self.key(for: (a + c) / 2)
        let o = Self.origin(of: key)
        let f = SIMD3<Float>(facing)
        tiles[key, default: [:]][kind.slot, default: MeshBatch()]
            .addQuad(SIMD3<Float>(a - o), SIMD3<Float>(b - o), SIMD3<Float>(c - o), SIMD3<Float>(d - o), facing: f, uv: kind.paletteUV)
    }

    mutating func triangle(_ kind: SurfaceKind, _ a: Vec3, _ b: Vec3, _ c: Vec3, facing: Vec3) {
        let key = Self.key(for: (a + b + c) / 3)
        let o = Self.origin(of: key)
        tiles[key, default: [:]][kind.slot, default: MeshBatch()]
            .addTriangle(SIMD3<Float>(a - o), SIMD3<Float>(b - o), SIMD3<Float>(c - o), facing: SIMD3<Float>(facing), uv: kind.paletteUV)
    }

    /// Box with its bottom-centre at `base`, size (width x, height y, depth z) before yaw about +Y.
    mutating func box(_ kind: SurfaceKind, base: Vec3, size: Vec3, yaw: Double, skipBottom: Bool = true) {
        let s = sin(yaw), c = cos(yaw)
        func p(_ x: Double, _ y: Double, _ z: Double) -> Vec3 {
            Vec3(base.x + x * c + z * s, base.y + y, base.z - x * s + z * c)
        }
        let hx = size.x / 2, hz = size.z / 2, h = size.y
        let v000 = p(-hx, 0, -hz), v100 = p(hx, 0, -hz), v110 = p(hx, h, -hz), v010 = p(-hx, h, -hz)
        let v001 = p(-hx, 0, hz), v101 = p(hx, 0, hz), v111 = p(hx, h, hz), v011 = p(-hx, h, hz)
        let centre = p(0, h / 2, 0)
        func face(_ a: Vec3, _ b: Vec3, _ cc: Vec3, _ d: Vec3) {
            let mid = (a + cc) / 2
            quad(kind, a, b, cc, d, facing: mid - centre)
        }
        face(v010, v110, v111, v011) // top
        face(v000, v100, v110, v010)
        face(v001, v101, v111, v011)
        face(v000, v001, v011, v010)
        face(v100, v101, v111, v110)
        if !skipBottom { face(v000, v100, v101, v001) }
    }
}
