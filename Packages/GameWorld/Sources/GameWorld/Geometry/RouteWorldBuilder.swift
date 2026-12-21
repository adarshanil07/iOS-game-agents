// Owner: gameplay-engineer. RealityKit side: merged tile meshes as entities.
import CoreContracts
import CoreGraphics
import Foundation
import RealityKit
import simd
import WorldAssets

/// Handle to the built static world. Tiles are entities with one mesh part per surface kind.
@MainActor
struct BuiltWorld {
    let root: Entity
    let tiles: [TileInfo]
    let counts: RouteGeometry.Counts

    struct TileInfo {
        let key: TileKey
        let centre: SIMD3<Float>
        let partCount: Int
        let triangles: Int
    }

    var totalTriangles: Int { tiles.reduce(0) { $0 + $1.triangles } }
    var totalParts: Int { tiles.reduce(0) { $0 + $1.partCount } }

    /// Estimate of what the GPU draws: tiles whose bounding sphere intersects the view cone out to `far`.
    /// RealityKit exposes no draw-call counter, so parts (one per tile and material) stand in for draw calls.
    func visible(from position: SIMD3<Float>, forward: SIMD3<Float>, fovDegrees: Float, far: Float) -> (parts: Int, triangles: Int) {
        let halfDiag = Float(TileSink.tileSize) * 0.7072
        let cosHalf = cos((fovDegrees * 1.6 / 2) * .pi / 180) // generous horizontal FOV for landscape
        var parts = 0, tris = 0
        for t in tiles {
            let d = t.centre - position
            let dist = simd_length(d)
            if dist - halfDiag > far { continue }
            if dist > halfDiag, simd_dot(d / dist, forward) < cosHalf - sin(min(halfDiag / dist, 1)) { continue }
            parts += t.partCount; tris += t.triangles
        }
        return (parts, tris)
    }
}

/// A geometry build that ended without being cancelled and without producing the whole route.
enum GeometryError: Error { case incomplete }

enum RouteWorldBuilder {
    /// Pure geometry step; safe to run off the main actor.
    static func geometry(for route: RouteSectionData) -> RouteGeometry { RouteGeometry(route: RouteRunOn.extended(route)) }

    /// As `geometry(for:)`, but a cancelled build throws instead of returning partial geometry.
    static func geometryOrThrow(for route: RouteSectionData) throws -> RouteGeometry {
        let g = geometry(for: route)
        if Task.isCancelled { throw CancellationError() }
        guard g.isComplete else { throw GeometryError.incomplete }
        return g
    }

    @MainActor
    static func build(_ geometry: RouteGeometry, materials: [SurfaceKind: any Material] = SurfaceMaterials.flat()) throws -> BuiltWorld {
        let root = Entity()
        root.name = "routeWorld"
        var infos: [BuiltWorld.TileInfo] = []
        for (key, batches) in geometry.sink.tiles.sorted(by: { ($0.key.x, $0.key.z) < ($1.key.x, $1.key.z) }) {
            var descriptors: [MeshDescriptor] = []
            var mats: [any Material] = []
            var tris = 0
            for kind in SurfaceKind.allCases {
                guard let batch = batches[kind], !batch.isEmpty else { continue }
                var d = MeshDescriptor(name: "\(key.x)_\(key.z)_\(kind)")
                d.positions = MeshBuffers.Positions(batch.positions)
                d.normals = MeshBuffers.Normals(batch.normals)
                d.textureCoordinates = MeshBuffers.TextureCoordinates(batch.uvs)
                d.primitives = .triangles(batch.indices)
                d.materials = .allFaces(UInt32(mats.count))
                descriptors.append(d)
                mats.append(materials[kind] ?? SurfaceMaterials.fallback)
                tris += batch.triangleCount
            }
            guard !descriptors.isEmpty else { continue }
            let mesh = try MeshResource.generate(from: descriptors)
            let entity = ModelEntity(mesh: mesh, materials: mats)
            let o = TileSink.origin(of: key)
            entity.name = "tile_\(key.x)_\(key.z)"
            entity.position = SIMD3<Float>(o)
            root.addChild(entity)
            infos.append(.init(key: key, centre: SIMD3<Float>(o), partCount: descriptors.count, triangles: tris))
        }
        return BuiltWorld(root: root, tiles: infos, counts: geometry.counts)
    }
}

/// Shared materials (one instance per slot, shared by every tile). `flat()` is the no-asset fallback; `textured()`
/// puts the T-106 PBR sets (albedo sRGB, normal, single-channel AO and roughness) on ground, asphalt, kerb and
/// concrete, and the palette texture on the merged plain-colour slot.
@MainActor
enum SurfaceMaterials {
    static let fallback = flatMaterial(0.9, 0.55, 0.1)

    static func flatMaterial(_ r: Double, _ g: Double, _ b: Double) -> SimpleMaterial {
        SimpleMaterial(color: .init(red: r, green: g, blue: b, alpha: 1), roughness: 0.95, isMetallic: false)
    }

    /// Colour of every plain-colour kind (sRGB, ART_STYLE palette). The palette texture and `flat()` read this.
    static func colour(of kind: SurfaceKind) -> SIMD3<Double> {
        switch kind {
        case .ground: [0.435, 0.541, 0.333]
        case .asphalt: [0.333, 0.341, 0.357]
        case .lineWhite: [0.95, 0.95, 0.92]
        case .kerb: [0.725, 0.722, 0.698]
        case .concrete: [0.6, 0.6, 0.58]
        case .pole: [0.55, 0.57, 0.6]
        case .steel: [0.663, 0.682, 0.702]
        case .signPlate: [0.95, 0.95, 0.95]
        case .cameraBox: [0.95, 0.8, 0.1]
        case .wallRender: [0.812, 0.784, 0.722]
        case .wallBrick: [0.557, 0.353, 0.271]
        case .wallShed: [0.486, 0.541, 0.6]
        case .wallGlass: [0.45, 0.62, 0.72]
        case .roof: [0.478, 0.294, 0.227]
        case .fasciaSupermarket: [0.85, 0.35, 0.15]
        case .fasciaPetrol: [0.15, 0.55, 0.35]
        case .fasciaFood: [0.75, 0.2, 0.25]
        case .fasciaGeneric: [0.3, 0.4, 0.7]
        case .prop: [0.9, 0.55, 0.1]
        case .propBollard: [0.92, 0.92, 0.9]
        case .propBarrier: [0.78, 0.1, 0.1]
        case .propRoadworks: [0.96, 0.5, 0.04]
        case .paint: [0.7, 0.7, 0.7]
        }
    }

    static func flat() -> [SurfaceKind: any Material] {
        var out: [SurfaceKind: any Material] = [:]
        for kind in SurfaceKind.allCases where kind.slot == kind {
            let c = colour(of: kind)
            out[kind] = flatMaterial(c.x, c.y, c.z)
        }
        return out
    }

    /// Metres of ground one texture repeat covers (the manifest's `tileMetres`).
    static let asphaltRepeatMetres: Float = 4
    static let kerbRepeatMetres: Float = 2
    static let grassRepeatMetres: Float = 4

    static func textured() async throws -> [SurfaceKind: any Material] {
        var materials = flat()
        materials[.asphalt] = try await pbr("mat_asphalt", repeatMetres: asphaltRepeatMetres)
        let kerb = try await pbr("mat_kerb", repeatMetres: kerbRepeatMetres)
        materials[.kerb] = kerb
        materials[.concrete] = try await pbr("mat_concrete", repeatMetres: kerbRepeatMetres)
        materials[.ground] = try await pbr("mat_verge_grass", repeatMetres: grassRepeatMetres, tint: [0.79, 1.0, 0.86])
        materials[.paint] = try await paletteMaterial()
        return materials
    }

    /// One manifest set: `<name>_albedo` (sRGB colour), `_normal`, `_ao` and `_roughness` (single channel, raw).
    static func pbr(_ name: String, repeatMetres: Float, tint: SIMD3<Float>? = nil) async throws -> PhysicallyBasedMaterial {
        func texture(_ suffix: String, _ semantic: TextureResource.Semantic) async throws -> PhysicallyBasedMaterial.Texture {
            .init(try await TextureResource(named: "\(name)_\(suffix)", in: WorldAssets.bundle, options: .init(semantic: semantic)))
        }
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(texture: try await texture("albedo", .color))
        // The grass albedo reads dry and beige in the sun; a tint pulls it to the ART_STYLE verge green.
        if let tint { m.baseColor.tint = .init(red: CGFloat(tint.x), green: CGFloat(tint.y), blue: CGFloat(tint.z), alpha: 1) }
        m.normal = .init(texture: try await texture("normal", .normal))
        m.ambientOcclusion = .init(texture: try await texture("ao", .scalar))
        m.roughness = .init(texture: try await texture("roughness", .scalar))
        m.metallic = .init(floatLiteral: 0)
        m.textureCoordinateTransform = .init(scale: SIMD2<Float>(repeating: 1 / repeatMetres))
        return m
    }

    /// One pixel per plain-colour kind; vertices point at their pixel's centre (same trick as `MaterialMerge`).
    static func paletteMaterial() async throws -> PhysicallyBasedMaterial {
        var bytes: [UInt8] = []
        for kind in SurfaceKind.palette {
            let c = colour(of: kind)
            for v in [c.x, c.y, c.z, 1] { bytes.append(UInt8((max(0, min(1, v)) * 255).rounded())) }
        }
        let width = SurfaceKind.palette.count
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: width, height: 1, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                  bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                                  provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent)
        else { throw CocoaError(.coderInvalidValue) }
        let texture = try await TextureResource(image: image, withName: nil, options: .init(semantic: .color, mipmapsMode: .none))
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(texture: .init(texture))
        m.roughness = .init(floatLiteral: 0.85)
        m.metallic = .init(floatLiteral: 0)
        return m
    }
}
