// Owner: gameplay-engineer. USDZ models from WorldAssets, loaded once and cloned (meshes and materials are shared).
import CoreContracts
import RealityKit
import simd
import WorldAssets

enum SceneModelError: Error { case emptyModel(String) }

@MainActor
struct SceneModels {
    private var templates: [String: (entity: Entity, extents: SIMD3<Float>)] = [:]
    /// Number of mesh parts (about one draw call each) in each template, for the draw estimate.
    private(set) var partCounts: [String: Int] = [:]

    nonisolated static let vehicleAssets = ["car_nippy", "traffic_hatchback", "traffic_saloon", "traffic_van", "traffic_lorry", "traffic_bus"]
    nonisolated static let propAssets = ["camera_fixed_yellow", "van_speedcamera", "sign_camera_ahead", "sign_national_limit",
                             "sign_speed_20", "sign_speed_30", "sign_speed_40", "sign_speed_50", "sign_speed_60"]

    /// Loads every model asynchronously (call during the loading screen). Throws if one is missing or empty.
    static func load() async throws -> SceneModels {
        var models = SceneModels()
        for name in vehicleAssets + propAssets {
            try Task.checkCancellation()
            var entity = try await Entity(named: name, in: WorldAssets.bundle)
            if vehicleAssets.contains(name) { entity = try await MaterialMerge.merge(entity, name: name).entity }
            let extents = entity.visualBounds(relativeTo: nil).extents
            guard extents.x > 0.01, extents.y > 0.01, extents.z > 0.01 else { throw SceneModelError.emptyModel(name) }
            models.templates[name] = (entity, extents)
            models.partCounts[name] = Self.partCount(entity)
        }
        return models
    }

    /// Model for a traffic type from `traffic.json: mix`. Types without their own model reuse the closest one,
    /// scaled to their `sizesMetres` box (estate, SUV and cab use the saloon; small and delivery vans use the van).
    static func assetName(forTraffic type: String) -> String {
        switch type {
        case "hatchback": "traffic_hatchback"
        case "smallVan", "deliveryVan": "traffic_van"
        case "bus": "traffic_bus"
        case "lorry": "traffic_lorry"
        default: "traffic_saloon"
        }
    }

    /// Nil for kinds with nothing to draw (the helicopter has no model in the slice).
    static func assetName(for kind: VehicleKind) -> String? {
        switch kind {
        case .player: "car_nippy"          // the only car model in the slice; every CarID uses it
        case .traffic(let type): assetName(forTraffic: type)
        case .police: "traffic_saloon"
        case .helicopter: nil
        }
    }

    /// A vehicle entity fitted to `size` (length, width, height in `VehicleState.size` order). The returned parent
    /// is what moves; the model child carries the scale, so the parent's transform stays a pure pose.
    func makeVehicle(for kind: VehicleKind, size: Vec3) -> Entity? {
        guard let name = Self.assetName(for: kind), let t = templates[name] else { return nil }
        let parent = Entity()
        let model = t.entity.clone(recursive: true)
        model.scale = SIMD3<Float>(Float(size.y) / t.extents.x, Float(size.z) / t.extents.y, Float(size.x) / t.extents.z)
        parent.addChild(model)
        return parent
    }

    private static func partCount(_ entity: Entity) -> Int {
        var n = 0
        if let model = (entity as? ModelEntity)?.model { n += model.mesh.contents.models.reduce(0) { $0 + $1.parts.count } }
        for child in entity.children { n += partCount(child) }
        return n
    }

    /// Mesh parts of a model (one per material), 0 if unknown.
    func parts(of asset: String) -> Int { partCounts[asset] ?? 0 }

    func makeProp(_ asset: String) -> Entity? { templates[asset]?.entity.clone(recursive: true) }
}
