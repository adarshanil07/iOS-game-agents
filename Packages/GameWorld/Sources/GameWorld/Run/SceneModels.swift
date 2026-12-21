// Owner: gameplay-engineer. USDZ models from WorldAssets, loaded once and cloned (meshes and materials are shared).
import CoreContracts
import RealityKit
import simd
import WorldAssets

enum SceneModelError: Error { case emptyModel(String) }

@MainActor
struct SceneModels {
    private var templates: [String: (entity: Entity, extents: SIMD3<Float>)] = [:]
    /// The unmerged originals (wheel nodes, lamps, clear-coat) for the player car and the nearest traffic.
    private var detailedTemplates: [String: (entity: Entity, extents: SIMD3<Float>)] = [:]
    /// Mesh parts (about one draw each) of each unmerged vehicle model.
    private(set) var detailedPartCounts: [String: Int] = [:]
    /// Number of mesh parts (about one draw call each) in each template, for the draw estimate.
    private(set) var partCounts: [String: Int] = [:]

    nonisolated static let vehicleAssets = ["car_nippy", "car_saunter", "car_errand", "traffic_hatchback", "traffic_saloon", "traffic_estate",
                                       "traffic_van", "traffic_cab", "traffic_lorry", "traffic_bus"]
    nonisolated static let propAssets = ["camera_fixed_yellow", "van_speedcamera", "sign_camera_ahead", "sign_national_limit",
                             "sign_speed_20", "sign_speed_30", "sign_speed_40", "sign_speed_50", "sign_speed_60"]

    /// Loads every model asynchronously (call during the loading screen). Throws if one is missing or empty.
    static func load() async throws -> SceneModels {
        var models = SceneModels()
        for name in vehicleAssets + propAssets {
            try Task.checkCancellation()
            var entity = try await Entity(named: name, in: WorldAssets.bundle)
            if vehicleAssets.contains(name) {
                let original = entity
                entity = try await MaterialMerge.merge(original, name: name).entity
                let detailed = try await VehicleModelBuilder.build(original, name: name)
                let e = detailed.visualBounds(relativeTo: nil).extents
                guard e.x > 0.01, e.y > 0.01, e.z > 0.01 else { throw SceneModelError.emptyModel(name) }
                models.detailedTemplates[name] = (detailed, e)
                models.detailedPartCounts[name] = Self.partCount(detailed)
            }
            let extents = entity.visualBounds(relativeTo: nil).extents
            guard extents.x > 0.01, extents.y > 0.01, extents.z > 0.01 else { throw SceneModelError.emptyModel(name) }
            models.templates[name] = (entity, extents)
            models.partCounts[name] = Self.partCount(entity)
        }
        return models
    }

    /// Model for a traffic type from `traffic.json: mix`. Types without their own model reuse the closest one,
    /// scaled to their `sizesMetres` box (SUV uses the saloon; small and delivery vans use the van).
    static func assetName(forTraffic type: String) -> String {
        switch type {
        case "hatchback": "traffic_hatchback"
        case "estate": "traffic_estate"
        case "blackCab", "cab": "traffic_cab"
        case "smallVan", "deliveryVan": "traffic_van"
        case "bus": "traffic_bus"
        case "lorry": "traffic_lorry"
        default: "traffic_saloon"
        }
    }

    /// Nil for kinds with nothing to draw (the helicopter has no model in the slice).
    static func assetName(for kind: VehicleKind) -> String? {
        switch kind {
        case .player(let car):
            switch car.rawValue {
            case "saunter": "car_saunter"
            case "errand": "car_errand"
            default: "car_nippy"          // the other CarIDs have no model of their own yet
            }
        case .traffic(let type): assetName(forTraffic: type)
        case .police: "traffic_saloon"
        case .helicopter: nil
        }
    }

    /// A vehicle entity fitted to `size` (length, width, height in `VehicleState.size` order). The returned parent
    /// is what moves; the model child carries the scale, so the parent's transform stays a pure pose.
    /// `detailed` gives the unmerged model (player and nearest traffic); otherwise the one-draw merged model.
    func makeVehicle(for kind: VehicleKind, size: Vec3, detailed: Bool = false) -> Entity? {
        guard let model = makeVehicleModel(for: kind, size: size, detailed: detailed) else { return nil }
        let parent = Entity()
        parent.addChild(model)
        return parent
    }

    /// Just the scaled model, for swapping inside an existing parent.
    func makeVehicleModel(for kind: VehicleKind, size: Vec3, detailed: Bool) -> Entity? {
        guard let name = Self.assetName(for: kind),
              let t = (detailed ? detailedTemplates[name] : nil) ?? templates[name] else { return nil }
        let model = t.entity.clone(recursive: true)
        model.scale = SIMD3<Float>(Float(size.y) / t.extents.x, Float(size.z) / t.extents.y, Float(size.x) / t.extents.z)
        return model
    }

    /// Mesh parts of the unmerged model a vehicle kind uses, 0 for kinds with none.
    func detailedParts(for kind: VehicleKind) -> Int { Self.assetName(for: kind).flatMap { detailedPartCounts[$0] } ?? 0 }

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
