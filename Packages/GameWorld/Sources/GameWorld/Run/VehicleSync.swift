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
        /// Smoothed nose-up angle (radians) at the previous and current tick.
        var pitchPrevious: Double = 0
        var pitch: Double = 0
    }

    let root = Entity()
    private let models: SceneModels
    private var tracked: [VehicleID: Tracked] = [:]
    private var stale: [VehicleID] = []
    private var stamp: UInt32 = 0
    private(set) var player: (previous: Pose, current: Pose)?
    private var playerEntity: Entity?
    private var playerPitch: (previous: Double, current: Double) = (0, 0)

    /// A jump bigger than this between two ticks is a teleport (respawn, reset), not motion to interpolate.
    static let teleportMetres = 8.0

    init(models: SceneModels) { self.models = models }

    var vehicleCount: Int { tracked.count }

    /// Current smoothed tilt of a tracked traffic vehicle (radians); nil once it has despawned.
    func pitch(of id: VehicleID) -> Double? { tracked[id]?.pitch }

    /// Current smoothed tilt of the player's vehicle (radians); zero before the first record.
    var playerPitchNow: Double { playerPitch.current }

    /// Call once after every simulation tick with the new state.
    func record(_ state: RunState, dt: Double = 1.0 / 60) { record(player: state.player, vehicles: state.vehicles, dt: dt) }

    func record(player playerState: VehicleState, vehicles: [VehicleState], dt: Double) {
        stamp &+= 1
        recordPlayer(playerState, dt: dt)
        for v in vehicles {
            if var t = tracked[v.id] {
                let jumped = Self.isTeleport(t.current, v.pose)
                t.previous = jumped ? v.pose : t.current
                t.pitchPrevious = jumped ? 0 : t.pitch
                t.pitch = jumped ? 0 : Self.nextPitch(t.pitch, from: t.current, to: v.pose, dt: dt)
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

    private func recordPlayer(_ v: VehicleState, dt: Double) {
        if let p = player {
            let jumped = Self.isTeleport(p.current, v.pose)
            player = (jumped ? v.pose : p.current, v.pose)
            playerPitch = jumped ? (0, 0) : (playerPitch.current, Self.nextPitch(playerPitch.current, from: p.current, to: v.pose, dt: dt))
        } else {
            playerPitch = (0, 0)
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
        for (_, t) in tracked { Self.place(t.entity, t.previous, t.current, alpha, t.pitchPrevious, t.pitch) }
        if let p = player, let e = playerEntity { Self.place(e, p.previous, p.current, alpha, playerPitch.previous, playerPitch.current) }
    }

    private static func place(_ entity: Entity, _ a: Pose, _ b: Pose, _ alpha: Double, _ pitchA: Double, _ pitchB: Double) {
        let (p, q) = RenderSpace.interpolate(a, b, alpha: alpha)
        entity.position = p
        entity.orientation = q * simd_quatf(angle: Float(pitchA + (pitchB - pitchA) * alpha), axis: [1, 0, 0])
    }

    /// Largest nose-up or nose-down tilt, radians (20 degrees).
    static let maxPitch = 0.35
    /// Below this much travel along the heading in one tick (metres) the vehicle counts as stopped and keeps its tilt.
    static let stoppedRunMetres = 0.003
    /// Time constant of the ease towards the slope, and the fastest the tilt may change (radians per second).
    static let pitchTau = 0.12
    static let maxPitchRate = 1.0

    /// The new tilt after one tick of `dt` seconds. The slope is the climb over the distance travelled along the
    /// vehicle's heading, so reversing up a ramp gives the same nose-up tilt as driving up it. A stopped vehicle
    /// holds its tilt; a jump in height eases in instead of snapping.
    static func nextPitch(_ current: Double, from a: Pose, to b: Pose, dt: Double) -> Double {
        let d = b.position - a.position
        let run = d.x * -sin(b.yaw) + d.z * -cos(b.yaw)
        guard abs(run) > stoppedRunMetres, dt > 0 else { return current }
        let target = max(-maxPitch, min(maxPitch, atan(d.y / run)))
        let eased = (target - current) * (1 - exp(-dt / pitchTau))
        let limit = maxPitchRate * dt
        return current + max(-limit, min(limit, eased))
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
        playerPitch = (0, 0)
    }
}
