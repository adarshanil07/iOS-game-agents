// Owner: gameplay-engineer. T-135: draws the planned buildings with instancing. One entity per (model, LOD), so the
// whole street is about 20 draws however many buildings are near; LOD comes from distance to the player.
import CoreContracts
import Foundation
import RealityKit
import simd
import WorldAssets

/// Mesh and materials of one T-134 model, loaded once.
struct BuildingMesh {
    var mesh: MeshResource
    var materials: [any Material]
    var triangles: Int
}

@MainActor
struct BuildingAssets {
    static let lodCount = 3
    var houses: [BuildingType: [BuildingMesh]] = [:]
    var roofs: [RoofKind: [BuildingMesh]] = [:]

    /// Loads every type at every LOD (call on the loading screen). Missing files throw.
    static func load() async throws -> BuildingAssets {
        var a = BuildingAssets()
        for type in BuildingType.allCases {
            for lod in 0..<lodCount { a.houses[type, default: []].append(try await Self.mesh("bld_\(type.stem)_lod\(lod)")) }
        }
        for roof in RoofKind.allCases {
            for lod in 0..<lodCount { a.roofs[roof, default: []].append(try await Self.mesh("bld_roof_\(roof.stem)_lod\(lod)")) }
        }
        return a
    }

    /// The loading-screen entry point: if any LOD file is missing, use no instanced models, so only the baked boxes show.
    /// Cancellation still propagates. Logs once in DEBUG.
    static func loadOrFallback(_ loader: () async throws -> BuildingAssets = { try await BuildingAssets.load() }) async throws -> BuildingAssets {
        do { return try await loader() } catch is CancellationError { throw CancellationError() } catch {
            #if DEBUG
            NSLog("T-135 building models failed to load (%@); using baked boxes", String(describing: error))
            #endif
            return BuildingAssets()
        }
    }

    private static func mesh(_ name: String) async throws -> BuildingMesh {
        try Task.checkCancellation()
        let entity = try await Entity(named: name, in: WorldAssets.bundle)
        guard let model = firstModel(entity) else { throw SceneModelError.emptyModel(name) }
        let tris = model.mesh.contents.models.reduce(0) { n, m in n + m.parts.reduce(0) { $0 + ($1.triangleIndices?.count ?? 0) / 3 } }
        return BuildingMesh(mesh: model.mesh, materials: model.materials, triangles: tris)
    }

    private static func firstModel(_ e: Entity) -> ModelComponent? {
        if let m = e.components[ModelComponent.self] { return m }
        for c in e.children { if let m = firstModel(c) { return m } }
        return nil
    }
}

@MainActor
final class BuildingStreamer {
    /// Distance bands, metres: LOD0 below the first, LOD1 below the second, LOD2 to the stream radius.
    static let lodMetres: [Float] = [70, 180]
    /// The instance sets are rebuilt only after the player moved this far.
    static let rebuildMetres: Float = 20
    /// A building changes LOD only after passing the band edge by this much, so it does not flicker at the edge.
    static let lodHysteresisMetres: Float = 10

    let root = Entity()
    let placements: [BuildingPlacement]
    private let radius: Float
    private var buckets: [Bucket] = []
    private var lastCentre: SIMD2<Float>?
    private var lastLOD: [Int?]
    /// The stream radius now in force (after the quality scale).
    var effectiveRadius: Float { radius * densityScale }
    private(set) var liveBuildings = 0
    private(set) var liveTriangles = 0
    /// Scales the stream radius (a quality hook: 1 = full, below 1 draws fewer, nearer buildings).
    var densityScale: Float = 1 { didSet { if densityScale != oldValue { lastCentre = nil } } }

    private struct Bucket {
        var entity: Entity
        var data: LowLevelInstanceData
        var capacity: Int
        var triangles: Int
        /// nil for house models, else the roof kind.
        var type: BuildingType?
        var roof: RoofKind?
        var lod: Int
    }

    init(placements: [BuildingPlacement], assets: BuildingAssets, radius: Float) {
        self.placements = placements
        self.radius = radius
        lastLOD = [Int?](repeating: nil, count: placements.count)
        root.name = "buildings"
        let bounds = Self.bounds(of: placements)
        for type in BuildingType.allCases {
            let count = placements.filter { $0.type == type }.count
            guard count > 0, let meshes = assets.houses[type] else { continue }
            for lod in 0..<meshes.count { add(meshes[lod], capacity: min(count, 600), type: type, roof: nil, lod: lod, bounds: bounds) }
            if let kind = type.roof, let roofs = assets.roofs[kind] {
                for lod in 0..<roofs.count { add(roofs[lod], capacity: min(count, 600), type: type, roof: kind, lod: lod, bounds: bounds) }
            }
        }
    }

    var entities: [Entity] { buckets.map(\.entity) }
    /// Mesh parts drawn by the instanced buildings (one draw per non-empty bucket and material).
    var liveParts: Int { buckets.reduce(0) { $0 + ($1.entity.isEnabled ? max($1.entity.components[ModelComponent.self]?.materials.count ?? 1, 1) : 0) } }

    private static func bounds(of p: [BuildingPlacement]) -> BoundingBox {
        guard let f = p.first else { return BoundingBox(min: .zero, max: .zero) }
        var lo = SIMD3<Float>(f.centre.x, -5, f.centre.y), hi = SIMD3<Float>(f.centre.x, 60, f.centre.y)
        for b in p {
            lo = simd_min(lo, SIMD3(b.centre.x - 60, -5, b.centre.y - 60)); hi = simd_max(hi, SIMD3(b.centre.x + 60, 60, b.centre.y + 60))
        }
        return BoundingBox(min: lo, max: hi)
    }

    private func add(_ m: BuildingMesh, capacity: Int, type: BuildingType, roof: RoofKind?, lod: Int, bounds: BoundingBox) {
        guard let data = try? LowLevelInstanceData(instanceCount: capacity) else { return }
        let entity = ModelEntity(mesh: m.mesh, materials: m.materials)
        guard let inst = try? MeshInstancesComponent(mesh: m.mesh, instances: data, bounds: bounds) else { return }
        entity.components.set(inst)
        entity.isEnabled = false
        entity.name = "buildings_\(type.stem)_\(roof?.stem ?? "wall")_lod\(lod)"
        root.addChild(entity)
        buckets.append(Bucket(entity: entity, data: data, capacity: capacity, triangles: m.triangles,
                              type: type, roof: roof, lod: lod))
    }

    /// LOD for a distance, `nil` beyond the radius.
    static func lod(forDistance d: Float, radius: Float) -> Int? {
        guard d <= radius else { return nil }
        return d < lodMetres[0] ? 0 : (d < lodMetres[1] ? 1 : 2)
    }

    /// LOD with hysteresis: a building keeps its `previous` LOD until it is `lodHysteresisMetres` past the band edge.
    static func lod(forDistance d: Float, radius: Float, previous: Int?) -> Int? {
        guard d <= radius else { return nil }
        guard var l = previous else { return lod(forDistance: d, radius: radius) }
        let h = lodHysteresisMetres
        while l < lodMetres.count, d >= lodMetres[l] + h { l += 1 }
        while l > 0, d < lodMetres[l - 1] - h { l -= 1 }
        return l
    }

    /// Re-sorts the buildings into LOD sets once the player has moved `rebuildMetres`.
    func update(player: SIMD3<Float>) {
        let c = SIMD2(player.x, player.z)
        if let last = lastCentre, simd_length(c - last) < Self.rebuildMetres { return }
        lastCentre = c
        var r = radius * densityScale
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "noBuildingModels") { r = -1 }   // screenshot "before": baked boxes only
        #endif
        // Transforms per bucket, filled in one pass over the placements.
        var lists = [[simd_float4x4]](repeating: [], count: buckets.count)
        var index: [Int: Int] = [:]
        for (i, b) in buckets.enumerated() { index[Self.key(b.type!, b.roof, b.lod)] = i }
        liveBuildings = 0
        for (n, p) in placements.enumerated() {
            let lod = Self.lod(forDistance: simd_length(p.centre - c), radius: r, previous: lastLOD[n])
            lastLOD[n] = lod
            guard let lod else { continue }
            if let i = index[Self.key(p.type, nil, lod)], lists[i].count < buckets[i].capacity {
                lists[i].append(BuildingPlan.modelTransform(p)); liveBuildings += 1
            }
            if let kind = p.type.roof, let i = index[Self.key(p.type, kind, lod)], lists[i].count < buckets[i].capacity {
                lists[i].append(BuildingPlan.roofTransform(p))
            }
        }
        var tris = 0
        for (i, b) in buckets.enumerated() {
            let list = lists[i]
            b.data.withMutableTransforms { t in
                for k in 0..<b.capacity { t[k] = k < list.count ? list[k] : simd_float4x4() }   // zero matrix hides the spare
            }
            b.entity.isEnabled = !list.isEmpty
            tris += list.count * b.triangles
        }
        liveTriangles = tris
        #if DEBUG
        NSLog("T-135 buildings live=%d draws=%d tris=%d", liveBuildings, liveParts, tris)
        #endif
    }

    private static func key(_ type: BuildingType, _ roof: RoofKind?, _ lod: Int) -> Int {
        type.rawValue * 100 + (roof.map { $0.rawValue + 1 } ?? 0) * 10 + lod
    }
}
