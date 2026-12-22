// Owner: gameplay-engineer. Signs, cameras and vans exist only near the player.
import RealityKit
import simd

/// Owns the prop entities of a run. Every prop has a slot with a position; an entity is built when the player is
/// within `activateMetres` and removed again beyond `dropMetres` (the gap stops flicker at the edge).
@MainActor
final class PropStreamer {
    struct Slot {
        var asset: String
        var position: SIMD3<Float>
        var orientation: simd_quatf
        var entity: Entity?
    }

    let root = Entity()
    private let models: SceneModels
    private(set) var slots: [Slot]
    private let baseActivateMetres: Float
    private let baseDropMetres: Float
    /// Stream radius multiplier from the render quality (Low streams less). Takes effect on the next `update`.
    var radiusScale: Float = 1
    var activateMetres: Float { baseActivateMetres * radiusScale }
    var dropMetres: Float { baseDropMetres * radiusScale }
    private(set) var liveCount = 0
    /// Other entities (the route tiles) that get the same sky light as the props.
    var extraReceivers: [Entity] = []
    private var linkedIBL: Entity?   // strong on purpose: a weak ref would hide the light going away
    /// Name of the sky light entity WorldLook adds as a child of the session root.
    static let iblName = "lookIBL"

    /// Instanced buildings (T-135), streamed with the same radius; nil in tests that only need props.
    let buildings: BuildingStreamer?

    /// Quality hook: 1 = full building radius, lower draws fewer and nearer buildings (applied at the next update).
    var buildingDensity: Float {
        get { buildings?.densityScale ?? 1 }
        set { buildings?.densityScale = max(0.1, min(newValue, 1)) }
    }

    init(models: SceneModels, slots: [Slot], buildings: BuildingStreamer? = nil, activateMetres: Float = WorldView.propActivateMetres,
         dropMetres: Float = WorldView.propDropMetres) {
        self.models = models
        self.buildings = buildings
        if let buildings { root.addChild(buildings.root) }
        self.slots = slots
        self.baseActivateMetres = activateMetres
        self.baseDropMetres = max(dropMetres, activateMetres)
        root.name = "props"
    }

    var totalCount: Int { slots.count }

    /// Mesh parts (about one draw call each) of the props that exist now.
    var liveParts: Int { slots.reduce(0) { $0 + ($1.entity == nil ? 0 : models.parts(of: $1.asset)) } + (buildings?.liveParts ?? 0) }

    /// Builds the props near `player` and removes the far ones.
    func update(player: SIMD3<Float>) {
        refreshLight()
        buildings?.update(player: player)
        let near = activateMetres * activateMetres, far = dropMetres * dropMetres
        for i in slots.indices {
            let d = slots[i].position - player
            let dist2 = d.x * d.x + d.z * d.z
            if slots[i].entity == nil {
                guard dist2 <= near, let model = models.makeProp(slots[i].asset) else { continue }
                model.position = slots[i].position
                model.orientation = slots[i].orientation
                root.addChild(model)
                if let ibl = linkedIBL { model.components.set(ImageBasedLightReceiverComponent(imageBasedLight: ibl)) }
                slots[i].entity = model
                liveCount += 1
            } else if dist2 > far {
                slots[i].entity?.removeFromParent()
                slots[i].entity = nil
                liveCount -= 1
            }
        }
    }

    /// Whether RealityKit applies a receiver on an ancestor to descendants is not documented, so every prop and tile
    /// gets its own. WorldLook swaps the light entity when the HDR arrives, so relink whenever it is a new entity.
    /// Cost per call: one scan of the session root's direct children, and a relink only on change.
    private func refreshLight() {
        let ibl = root.parent?.children.first { $0.name == Self.iblName }
        guard ibl !== linkedIBL else { return }
        linkedIBL = ibl
        let targets = slots.compactMap(\.entity) + extraReceivers + (buildings?.entities ?? [])
        for entity in targets {
            if let ibl {
                entity.components.set(ImageBasedLightReceiverComponent(imageBasedLight: ibl))
            } else {
                entity.components.remove(ImageBasedLightReceiverComponent.self)
            }
        }
    }
}
