// Owner: gameplay-engineer. Builds the "detailed" vehicle model for the player and nearest traffic (T-124).
import RealityKit

/// A T-123 car has about 20 mesh parts (8 body meshes, 3 per wheel). Drawn as is that costs about 20 draws, so
/// this keeps only what must move or glow as its own part and merges the rest with `MaterialMerge`:
/// the body (paint, glass, trim, indicators) in one part, each wheel (tyre, rim, trim) in one part under its
/// `wheel_*` node, and `lamp_head` and `lamp_tail` as they are (emissive, so brake lights can change).
/// About 7 draws a car. The clear-coat and the body's reflections are traded for the merged palette.
@MainActor
enum VehicleModelBuilder {
    static let wheelNames = ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"]
    static let keptLamps = ["lamp_head", "lamp_tail"]

    static func build(_ original: Entity, name: String) async throws -> Entity {
        let root = Entity()
        let source = original.clone(recursive: true)

        // Wheels: one merged mesh each, in the wheel's own space, under a node that keeps the wheel's transform.
        for wheelName in wheelNames {
            guard let wheel = source.findEntity(named: wheelName) else { continue }
            let holder = Entity()
            for child in wheel.children { holder.addChild(child.clone(recursive: true)) }
            let merged = try await MaterialMerge.merge(holder, name: "\(name)/\(wheelName)").entity
            merged.name = "\(wheelName)_mesh"
            let node = Entity()
            node.name = wheelName
            node.transform = wheel.transform
            node.addChild(merged)
            root.addChild(node)
        }

        // Body: everything under `body` except the two kept lamps, merged to one part, plus the lamps.
        if let body = source.findEntity(named: "body") {
            let lamps = keptLamps.compactMap { body.findEntity(named: $0) }
            let lampNode = Entity()
            lampNode.name = "lamps"
            lampNode.transform = body.transform
            for lamp in lamps {
                let copy = lamp.clone(recursive: true)
                copy.transform = lamp.transform
                lampNode.addChild(copy)
                lamp.removeFromParent()
            }
            let holder = Entity()
            holder.addChild(body)
            let merged = try await MaterialMerge.merge(holder, name: "\(name)/body").entity
            merged.name = "body"
            root.addChild(merged)
            root.addChild(lampNode)
        }
        return root
    }
}
