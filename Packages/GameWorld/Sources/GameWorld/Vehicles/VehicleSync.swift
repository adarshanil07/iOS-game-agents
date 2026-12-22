// Owner: gameplay-engineer. Keeps one entity per GameCore vehicle and interpolates between the last two ticks.
import CoreContracts
import RealityKit
import simd

/// One dictionary from GameCore ids to entities, created and removed from the state each tick.
/// The player and the nearest few traffic cars use the unmerged model (wheels spin and steer, tail lamps light);
/// the rest use the one-draw merged model (T-124).
@MainActor
final class VehicleSync {
    private struct Body {
        var entity: Entity
        var kind: VehicleKind
        var size: Vec3
        var detailed: Bool
        var rig: VehicleRig?
        var previous: Pose
        var current: Pose
        var stamp: UInt32 = 0
        /// Smoothed slope nose-up angle (radians) at the previous and current tick.
        var pitchPrevious = 0.0
        var pitch = 0.0
        /// Body pitch and roll from the car's load transfer (player only; level for traffic).
        var attitudePrevious = BodyAttitude.level
        var attitude = BodyAttitude.level
        /// Metres rolled along the heading, at the previous and current tick, and the front-wheel angle about +y.
        var travelledPrevious = 0.0
        var travelled = 0.0
        var steer: Float = 0
    }

    let root = Entity()
    private let models: SceneModels
    private var tracked: [VehicleID: Body] = [:]
    private var stale: [VehicleID] = []
    private var ranked: [(id: VehicleID, distance: Double)] = []
    private var stamp: UInt32 = 0
    private var playerBody: Body?
    var player: (previous: Pose, current: Pose)? { playerBody.map { ($0.previous, $0.current) } }

    /// A jump bigger than this between two ticks is a teleport (respawn, reset), not motion to interpolate.
    static let teleportMetres = 8.0

    init(models: SceneModels) {
        self.models = models
        #if DEBUG && canImport(UIKit)
        VehicleLineupDebug.presentIfRequested()
        #endif
    }

    var vehicleCount: Int { tracked.count }

    /// Traffic cars currently drawn with the unmerged model (for the draw budget and tests).
    var detailedTrafficCount: Int { tracked.values.reduce(0) { $0 + ($1.detailed ? 1 : 0) } }

    /// Current smoothed tilt of a tracked traffic vehicle (radians); nil once it has despawned.
    func pitch(of id: VehicleID) -> Double? { tracked[id]?.pitch }

    /// Whether a tracked traffic vehicle uses the unmerged model; nil once it has despawned.
    func isDetailed(_ id: VehicleID) -> Bool? { tracked[id]?.detailed }

    /// Current smoothed tilt of the player's vehicle (radians); zero before the first record.
    var playerPitchNow: Double { playerBody?.pitch ?? 0 }

    /// The player's entity, for tests and screenshots.
    var playerEntity: Entity? { playerBody?.entity }

    /// Wheel nodes found on the player's model (empty when it is merged).
    var playerWheelCount: Int { playerBody?.rig?.wheels.count ?? 0 }

    /// Call once after every simulation tick with the new state.
    func record(_ state: RunState, dt: Double = 1.0 / 60) { record(player: state.player, vehicles: state.vehicles, dt: dt) }

    func record(player playerState: VehicleState, vehicles: [VehicleState], dt: Double) {
        stamp &+= 1
        recordPlayer(playerState, dt: dt)
        for v in vehicles {
            if var b = tracked[v.id] {
                Self.advance(&b, to: v, dt: dt)
                b.stamp = stamp
                tracked[v.id] = b
            } else if let entity = models.makeVehicle(for: v.kind, size: v.size) {
                root.addChild(entity)
                var b = Body(entity: entity, kind: v.kind, size: v.size, detailed: false, rig: nil, previous: v.pose, current: v.pose)
                b.stamp = stamp
                tracked[v.id] = b
            }
        }
        stale.removeAll(keepingCapacity: true)
        for (id, b) in tracked where b.stamp != stamp { stale.append(id) }
        for id in stale {
            tracked[id]?.entity.removeFromParent()
            tracked[id] = nil
        }
        refreshDetail()
    }

    private func recordPlayer(_ v: VehicleState, dt: Double) {
        if var b = playerBody {
            Self.advance(&b, to: v, dt: dt)
            playerBody = b
        } else if let entity = models.makeVehicle(for: v.kind, size: v.size, detailed: true) {
            root.addChild(entity)
            var b = Body(entity: entity, kind: v.kind, size: v.size, detailed: true, rig: nil, previous: v.pose, current: v.pose)
            b.rig = entity.children.first.flatMap { VehicleRig(model: $0) }
            playerBody = b
        }
    }

    /// Moves one body's state on by a tick towards `v`.
    private static func advance(_ b: inout Body, to v: VehicleState, dt: Double) {
        let jumped = isTeleport(b.current, v.pose)
        b.previous = jumped ? v.pose : b.current
        b.pitchPrevious = jumped ? 0 : b.pitch
        b.pitch = jumped ? 0 : nextPitch(b.pitch, from: b.current, to: v.pose, dt: dt)
        b.attitudePrevious = jumped ? .level : b.attitude
        b.attitude = BodyAttitude.from(v.dynamics, pitchPerLoad: VehicleLook.pitchPerLoad, rollPerLoad: VehicleLook.rollPerLoad,
                                       maxPitch: VehicleLook.maxAttitudePitch, maxRoll: VehicleLook.maxAttitudeRoll)
        if jumped { b.attitudePrevious = b.attitude }
        b.travelledPrevious = b.travelled
        b.travelled += (v.dynamics?.forwardMps ?? v.speedMps) * dt
        b.steer = Float(-v.steerAngle)              // GameCore steer is right-positive; yaw about +y is left-positive
        b.current = v.pose
        if b.detailed { b.rig?.setBraking(v.lights.contains(.brake)) }
    }

    /// Distance a newcomer must beat the farthest detailed car by to take its slot (stops two similar cars swapping).
    private static let evictMarginMetres = 10.0

    /// Keeps detailed cars detailed while they stay within `keepMetres`, fills free slots with the nearest cars inside
    /// `promoteMetres`, and evicts the farthest detailed car only for a newcomer closer by `evictMarginMetres`.
    private func refreshDetail() {
        guard let p = playerBody?.current.position else { return }
        ranked.removeAll(keepingCapacity: true)
        var detailedCount = 0
        for (id, b) in tracked {
            let d = b.current.position - p
            let dist = (d.x * d.x + d.z * d.z).squareRoot()
            if b.detailed {
                detailedCount += 1
                if dist >= VehicleLook.keepMetres { setDetail(id, false); detailedCount -= 1 }
            } else if dist < VehicleLook.promoteMetres {
                ranked.append((id, dist))
            }
        }
        // Over the cap (the cap can shrink): drop the farthest.
        while detailedCount > VehicleLook.maxDetailedTraffic, let far = farthestDetailed(from: p) {
            setDetail(far.id, false)
            detailedCount -= 1
        }
        ranked.sort { $0.distance < $1.distance }
        for item in ranked {
            if detailedCount < VehicleLook.maxDetailedTraffic {
                if setDetail(item.id, true) { detailedCount += 1 }
            } else if let far = farthestDetailed(from: p), item.distance + Self.evictMarginMetres < far.distance {
                if setDetail(item.id, true) { setDetail(far.id, false) }
            } else {
                break
            }
        }
    }

    private func farthestDetailed(from p: Vec3) -> (id: VehicleID, distance: Double)? {
        var best: (id: VehicleID, distance: Double)?
        for (id, b) in tracked where b.detailed {
            let d = b.current.position - p
            let dist = (d.x * d.x + d.z * d.z).squareRoot()
            if best == nil || dist > best!.distance { best = (id, dist) }
        }
        return best
    }

    /// Swaps one traffic car's model; false when the kind has no detailed model or it cannot be made.
    @discardableResult
    private func setDetail(_ id: VehicleID, _ want: Bool) -> Bool {
        guard var b = tracked[id], b.detailed != want else { return false }
        guard models.detailedParts(for: b.kind) > 0 || !want,
              let model = models.makeVehicleModel(for: b.kind, size: b.size, detailed: want) else {
            // No detailed model for this kind: nothing to swap, and it never counts as detailed.
            return false
        }
        b.entity.children.first?.removeFromParent()
        b.entity.addChild(model)
        b.detailed = want
        b.rig = want ? VehicleRig(model: model) : nil
        tracked[id] = b
        return true
    }

    static func isTeleport(_ a: Pose, _ b: Pose) -> Bool {
        let d = a.position - b.position
        return simd_dot(d, d) > teleportMetres * teleportMetres
    }

    /// Moves every entity to its pose `alpha` of the way from the previous tick to the current one.
    func apply(alpha: Double) {
        for (_, b) in tracked { Self.place(b, alpha) }
        if let b = playerBody { Self.place(b, alpha) }
    }

    private static func place(_ b: Body, _ alpha: Double) {
        let slopeA = b.pitchPrevious + b.attitudePrevious.pitch, slopeB = b.pitch + b.attitude.pitch
        let (p, q) = RenderSpace.interpolate(b.previous, b.current,
                                             attitude: BodyAttitude(pitch: slopeA, roll: b.attitudePrevious.roll),
                                             BodyAttitude(pitch: slopeB, roll: b.attitude.roll), alpha: alpha)
        b.entity.position = p
        b.entity.orientation = q
        b.rig?.pose(travelled: b.travelledPrevious + (b.travelled - b.travelledPrevious) * alpha, steer: b.steer)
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
        for (_, b) in tracked { b.entity.removeFromParent() }
        tracked.removeAll()
        playerBody?.entity.removeFromParent()
        playerBody = nil
    }
}
