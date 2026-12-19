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
    let activateMetres: Float
    let dropMetres: Float
    private(set) var liveCount = 0

    init(models: SceneModels, slots: [Slot], activateMetres: Float = WorldView.propActivateMetres,
         dropMetres: Float = WorldView.propDropMetres) {
        self.models = models
        self.slots = slots
        self.activateMetres = activateMetres
        self.dropMetres = max(dropMetres, activateMetres)
        root.name = "props"
    }

    var totalCount: Int { slots.count }

    /// Mesh parts (about one draw call each) of the props that exist now.
    var liveParts: Int { slots.reduce(0) { $0 + ($1.entity == nil ? 0 : models.parts(of: $1.asset)) } }

    /// Builds the props near `player` and removes the far ones.
    func update(player: SIMD3<Float>) {
        let near = activateMetres * activateMetres, far = dropMetres * dropMetres
        for i in slots.indices {
            let d = slots[i].position - player
            let dist2 = d.x * d.x + d.z * d.z
            if slots[i].entity == nil {
                guard dist2 <= near, let model = models.makeProp(slots[i].asset) else { continue }
                model.position = slots[i].position
                model.orientation = slots[i].orientation
                root.addChild(model)
                slots[i].entity = model
                liveCount += 1
            } else if dist2 > far {
                slots[i].entity?.removeFromParent()
                slots[i].entity = nil
                liveCount -= 1
            }
        }
    }
}
