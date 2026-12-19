// Owner: gameplay-engineer. RealityKit side: merged tile meshes as entities.
import CoreContracts
import RealityKit
import simd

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
}

enum RouteWorldBuilder {
    /// Pure geometry step; safe to run off the main actor.
    static func geometry(for route: RouteSectionData) -> RouteGeometry { RouteGeometry(route: route) }

    @MainActor
    static func build(_ geometry: RouteGeometry) throws -> BuiltWorld {
        let root = Entity()
        root.name = "routeWorld"
        let materials = SurfaceMaterials.make()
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
                d.primitives = .triangles(batch.indices)
                d.materials = .allFaces(UInt32(mats.count))
                descriptors.append(d)
                mats.append(materials[kind] ?? materials[.prop]!)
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

/// Shared flat-colour materials (one instance per kind, shared by every tile). Placeholder look until final art.
@MainActor
enum SurfaceMaterials {
    static func make() -> [SurfaceKind: SimpleMaterial] {
        func m(_ r: Double, _ g: Double, _ b: Double) -> SimpleMaterial {
            SimpleMaterial(color: .init(red: r, green: g, blue: b, alpha: 1), roughness: 0.95, isMetallic: false)
        }
        return [
            .ground: m(0.42, 0.55, 0.34), .asphalt: m(0.22, 0.22, 0.24), .lineWhite: m(0.95, 0.95, 0.92),
            .kerb: m(0.66, 0.66, 0.64), .concrete: m(0.58, 0.58, 0.56), .pole: m(0.45, 0.47, 0.5),
            .signPlate: m(0.95, 0.95, 0.95), .cameraBox: m(0.95, 0.8, 0.1),
            .wallRender: m(0.82, 0.78, 0.7), .wallBrick: m(0.6, 0.35, 0.28), .wallShed: m(0.55, 0.6, 0.64),
            .wallGlass: m(0.45, 0.62, 0.72), .roof: m(0.36, 0.34, 0.34),
            .fasciaSupermarket: m(0.85, 0.35, 0.15), .fasciaPetrol: m(0.15, 0.55, 0.35),
            .fasciaFood: m(0.75, 0.2, 0.25), .fasciaGeneric: m(0.3, 0.4, 0.7), .prop: m(0.9, 0.55, 0.1),
        ]
    }
}
