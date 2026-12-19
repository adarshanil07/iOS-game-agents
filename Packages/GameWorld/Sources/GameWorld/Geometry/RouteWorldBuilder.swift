// Owner: gameplay-engineer. RealityKit side: merged tile meshes as entities.
import CoreContracts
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

enum RouteWorldBuilder {
    /// Pure geometry step; safe to run off the main actor.
    static func geometry(for route: RouteSectionData) -> RouteGeometry { RouteGeometry(route: route) }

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

/// Shared materials (one instance per kind, shared by every tile). Flat colours, with the WorldAssets PNGs on
/// road, kerb and concrete when `textured` is used.
@MainActor
enum SurfaceMaterials {
    static let fallback = flatMaterial(0.9, 0.55, 0.1)

    static func flatMaterial(_ r: Double, _ g: Double, _ b: Double) -> SimpleMaterial {
        SimpleMaterial(color: .init(red: r, green: g, blue: b, alpha: 1), roughness: 0.95, isMetallic: false)
    }

    static func flat() -> [SurfaceKind: any Material] {
        func m(_ r: Double, _ g: Double, _ b: Double) -> any Material { flatMaterial(r, g, b) }
        return [
            .ground: m(0.42, 0.55, 0.34), .asphalt: m(0.22, 0.22, 0.24), .lineWhite: m(0.95, 0.95, 0.92),
            .kerb: m(0.66, 0.66, 0.64), .concrete: m(0.58, 0.58, 0.56), .pole: m(0.45, 0.47, 0.5),
            .signPlate: m(0.95, 0.95, 0.95), .cameraBox: m(0.95, 0.8, 0.1),
            .wallRender: m(0.82, 0.78, 0.7), .wallBrick: m(0.6, 0.35, 0.28), .wallShed: m(0.55, 0.6, 0.64),
            .wallGlass: m(0.45, 0.62, 0.72), .roof: m(0.36, 0.34, 0.34),
            .fasciaSupermarket: m(0.85, 0.35, 0.15), .fasciaPetrol: m(0.15, 0.55, 0.35),
            .fasciaFood: m(0.75, 0.2, 0.25), .fasciaGeneric: m(0.3, 0.4, 0.7), .prop: m(0.9, 0.55, 0.1),
            .propBollard: m(0.92, 0.92, 0.9), .propBarrier: m(0.78, 0.1, 0.1), .propRoadworks: m(0.96, 0.5, 0.04),
        ]
    }

    /// Metres of ground one texture repeat covers.
    static let asphaltRepeatMetres: Float = 6
    static let kerbRepeatMetres: Float = 2

    /// `flat()` with road, kerb and concrete replaced by the WorldAssets textures. Throws if a texture is missing.
    static func textured() async throws -> [SurfaceKind: any Material] {
        var materials = flat()
        let asphalt = try await tiledMaterial("road_asphalt", repeatMetres: asphaltRepeatMetres, roughness: 0.9)
        let kerb = try await tiledMaterial("kerb_concrete", repeatMetres: kerbRepeatMetres, roughness: 0.9)
        materials[.asphalt] = asphalt
        materials[.kerb] = kerb
        materials[.concrete] = kerb
        return materials
    }

    private static func tiledMaterial(_ name: String, repeatMetres: Float, roughness: Float) async throws -> PhysicallyBasedMaterial {
        let resource = try await TextureResource(named: name, in: WorldAssets.bundle)
        var m = PhysicallyBasedMaterial()
        m.baseColor = .init(texture: .init(resource))
        m.roughness = .init(floatLiteral: roughness)
        m.metallic = .init(floatLiteral: 0)
        m.textureCoordinateTransform = .init(scale: SIMD2<Float>(repeating: 1 / repeatMetres))
        return m
    }
}
