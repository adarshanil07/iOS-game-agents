// Owner: gameplay-engineer. Handles to the wheels and lamps of one unmerged vehicle model (T-124).
import RealityKit
import UIKit
import simd

/// The model nodes the T-123 cars expose: `wheel_fl/fr/rl/rr` (Xforms at the wheel centre, spin about x) and
/// `lamp_head`, `lamp_tail` meshes with emissive materials. Built once per model clone; `pose` and `setBraking`
/// only touch existing entities, so per-frame use does not allocate.
@MainActor
struct VehicleRig {
    struct Wheel {
        let entity: Entity
        let front: Bool
        let radius: Float
    }

    private struct Lamp {
        let entity: ModelEntity
        let idle: [any Material]
        let lit: [any Material]
    }

    private(set) var wheels: [Wheel] = []
    private var tail: [Lamp] = []
    private(set) var braking = false

    /// Nil when the model has no wheel nodes at all (a merged model).
    init?(model: Entity) {
        for name in ["wheel_fl", "wheel_fr", "wheel_rl", "wheel_rr"] {
            guard let e = model.findEntity(named: name) else { continue }
            let h = e.visualBounds(relativeTo: e).extents.y
            // Bounds are in the wheel's own space; the model's fitted scale turns them into metres on the road.
            let radius = (h > 0.05 ? h / 2 : VehicleLook.fallbackWheelRadius) * abs(model.scale.y)
            wheels.append(Wheel(entity: e, front: name.hasPrefix("wheel_f"), radius: radius))
        }
        guard !wheels.isEmpty else { return nil }
        for e in Self.modelEntities(model) {
            guard let m = e.model else { continue }
            if e.name.hasPrefix("lamp_head") {
                e.model?.materials = m.materials.map { Self.emissive($0, VehicleLook.headOn) }
            } else if e.name.hasPrefix("lamp_tail") {
                let idle = m.materials.map { Self.emissive($0, VehicleLook.tailIdle) }
                e.model?.materials = idle
                tail.append(Lamp(entity: e, idle: idle, lit: m.materials.map { Self.emissive($0, VehicleLook.tailBrake) }))
            }
        }
    }

    var lampCount: Int { tail.count }

    /// Swaps the tail-lamp materials only when the state changes.
    mutating func setBraking(_ on: Bool) {
        guard on != braking else { return }
        braking = on
        for lamp in tail { lamp.entity.model?.materials = on ? lamp.lit : lamp.idle }
    }

    /// `travelled` is metres rolled (negative when reversing); `steer` is the front-wheel angle about +y (radians).
    func pose(travelled: Double, steer: Float) {
        for w in wheels {
            let turns = (travelled / Double(w.radius)).truncatingRemainder(dividingBy: 2 * .pi)
            let spin = simd_quatf(angle: Float(-turns), axis: [1, 0, 0])   // forward travel is -z: top of the tyre moves -z
            w.entity.orientation = w.front ? simd_quatf(angle: steer, axis: [0, 1, 0]) * spin : spin
        }
    }

    private static func emissive(_ material: any Material, _ intensity: Float) -> any Material {
        guard var m = material as? PhysicallyBasedMaterial else { return material }
        m.emissiveIntensity = intensity
        return m
    }

    private static func modelEntities(_ root: Entity) -> [ModelEntity] {
        var found: [ModelEntity] = []
        func walk(_ e: Entity) {
            if let m = e as? ModelEntity, m.model != nil { found.append(m) }
            for c in e.children { walk(c) }
        }
        walk(root)
        return found
    }
}
