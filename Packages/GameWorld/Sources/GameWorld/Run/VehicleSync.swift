// Owner: gameplay-engineer. Keeps one entity per GameCore vehicle and interpolates between the last two ticks.
import CoreContracts
import RealityKit
import simd

/// One dictionary from GameCore ids to entities, created and removed from the state each tick.
@MainActor
final class VehicleSync {
    private struct Tracked {
        var entity: Entity
        var previous: Pose
        var current: Pose
        var stamp: UInt32
    }

    let root = Entity()
    private let models: SceneModels
    private var tracked: [VehicleID: Tracked] = [:]
    private var stale: [VehicleID] = []
    private var stamp: UInt32 = 0
    private(set) var player: (previous: Pose, current: Pose)?
    private var playerEntity: Entity?

    /// A jump bigger than this between two ticks is a teleport (respawn, reset), not motion to interpolate.
    static let teleportMetres = 8.0

    init(models: SceneModels) { self.models = models }

    var vehicleCount: Int { tracked.count }

    /// Call once after every simulation tick with the new state.
    func record(_ state: RunState) {
        stamp &+= 1
        recordPlayer(state.player)
        for v in state.vehicles {
            if var t = tracked[v.id] {
                t.previous = Self.isTeleport(t.current, v.pose) ? v.pose : t.current
                t.current = v.pose
                t.stamp = stamp
                tracked[v.id] = t
            } else if let entity = models.makeVehicle(for: v.kind, size: v.size) {
                root.addChild(entity)
                tracked[v.id] = Tracked(entity: entity, previous: v.pose, current: v.pose, stamp: stamp)
            }
        }
        stale.removeAll(keepingCapacity: true)
        for (id, t) in tracked where t.stamp != stamp { stale.append(id) }
        for id in stale {
            tracked[id]?.entity.removeFromParent()
            tracked[id] = nil
        }
    }

    private func recordPlayer(_ v: VehicleState) {
        if let p = player {
            player = (Self.isTeleport(p.current, v.pose) ? v.pose : p.current, v.pose)
        } else {
            player = (v.pose, v.pose)
            if let entity = models.makeVehicle(for: v.kind, size: v.size) {
                root.addChild(entity)
                playerEntity = entity
            }
        }
    }

    static func isTeleport(_ a: Pose, _ b: Pose) -> Bool {
        let d = a.position - b.position
        return simd_dot(d, d) > teleportMetres * teleportMetres
    }

    /// Moves every entity to its pose `alpha` of the way from the previous tick to the current one.
    func apply(alpha: Double) {
        for (_, t) in tracked { Self.place(t.entity, t.previous, t.current, alpha) }
        if let p = player, let e = playerEntity { Self.place(e, p.previous, p.current, alpha) }
    }

    private static func place(_ entity: Entity, _ a: Pose, _ b: Pose, _ alpha: Double) {
        let (p, q) = RenderSpace.interpolate(a, b, alpha: alpha)
        entity.position = p
        entity.orientation = q * pitch(a, b)
    }

    /// Nose-up angle of the road under a vehicle, from its last tick's climb: a flat car on a ramp buries its
    /// wheels in the surface, so the body follows the gradient. Zero when it is not moving along the ground.
    static func pitch(_ a: Pose, _ b: Pose) -> simd_quatf {
        let d = b.position - a.position
        let run = (d.x * d.x + d.z * d.z).squareRoot()
        guard run > 1e-4 else { return simd_quatf(angle: 0, axis: [1, 0, 0]) }
        let angle = max(-0.35, min(0.35, atan2(d.y, run)))
        return simd_quatf(angle: Float(angle), axis: [1, 0, 0])
    }

    /// The player's interpolated position and yaw (for the camera).
    func playerPose(alpha: Double) -> Pose? {
        guard let p = player else { return nil }
        let yawDelta = ChaseCameraRig.wrap(p.current.yaw - p.previous.yaw)
        return Pose(position: p.previous.position + (p.current.position - p.previous.position) * alpha,
                    yaw: p.previous.yaw + yawDelta * alpha)
    }

    /// The player's interpolated position in render space (zero before the first record).
    func playerRenderPosition(alpha: Double) -> SIMD3<Float> {
        playerPose(alpha: alpha).map { RenderSpace.position($0.position) } ?? .zero
    }

    func removeAll() {
        for (_, t) in tracked { t.entity.removeFromParent() }
        tracked.removeAll()
        playerEntity?.removeFromParent()
        playerEntity = nil
        player = nil
    }
}
