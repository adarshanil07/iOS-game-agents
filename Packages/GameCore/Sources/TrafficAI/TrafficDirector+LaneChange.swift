// Owner: gameplay-engineer. Lane changes (R-TRF-5) and publishing poses.
import Foundation
import CoreContracts

extension TrafficDirector {
    /// Gap rules for moving `car` into `lane`: room ahead and behind, and never alongside the player.
    ///
    /// `braking` is for a car that has waited at the end of its lane: the fixed gaps are replaced by the room the other car needs to
    /// stop (closing speed squared over twice the hard brake, plus the minimum gap). A player coming up behind also needs time to react
    /// and brakes only comfortably, so it gets room for closing speed times `playerReactionSeconds` plus a comfortable stop, in every
    /// lane change (forced or normal).
    func laneIsClear(for car: TrafficCar, lane: Int, config: Config, braking: Bool = false) -> Bool {
        let lc = config.tuning.laneChange
        let f = config.tuning.following
        // `shift` puts cars on a neighbouring road (across a joint) on this car's distance scale.
        func clear(distance: Double, length: Double, speed: Double, isPlayer: Bool = false) -> Bool {
            if distance >= car.distance {
                let gap = (distance - length / 2) - (car.distance + car.length / 2)
                let closing = max(0, car.state.speedMps - speed)
                return gap >= (braking ? f.minGapMetres + closing * closing / (2 * f.maxBrakeMps2) : lc.minGapAheadMetres)
            }
            let gap = (car.distance - car.length / 2) - (distance + length / 2)
            let closing = max(0, speed - car.state.speedMps)
            var needed = braking ? f.minGapMetres + closing * closing / (2 * f.maxBrakeMps2) : lc.minGapBehindMetres
            if isPlayer {
                needed = max(needed, f.minGapMetres + closing * f.playerReactionSeconds + closing * closing / (2 * f.comfortableBrakeMps2))
            }
            return gap >= needed
        }
        for other in cars where other.state.id != car.state.id {
            guard let s = shift(slot: car.roadSlot, lane: lane, otherSlot: other.roadSlot, otherLanes: (other.lane, other.movingTarget ?? other.lane)) else { continue }
            if !clear(distance: other.distance + s, length: other.length, speed: other.state.speedMps) { return false }
        }
        for o in obstacles {
            guard let s = shift(slot: car.roadSlot, lane: lane, otherSlot: o.roadSlot, otherLanes: (o.lane, o.otherLane ?? o.lane)) else { continue }
            if !clear(distance: o.distance + s, length: o.length, speed: o.speed, isPlayer: o.isPlayer) { return false }
            if o.isPlayer, closestApproach(of: o, shift: s, to: car, within: lc.durationSeconds) < lc.neverIntoPlayerWithinMetres { return false }
        }
        return true
    }

    /// Smallest centre-to-centre distance along the road between `car` and `o` during the next `seconds`, if both keep
    /// their speed. The player must never be alongside while the car is crossing into the player's lane.
    private func closestApproach(of o: TrafficObstacle, shift: Double, to car: TrafficCar, within seconds: Double) -> Double {
        let start = o.distance + shift - car.distance
        let end = start + (o.speed - car.state.speedMps) * seconds
        return start * end <= 0 ? 0 : min(abs(start), abs(end))
    }

    /// Each idle car draws one chance per tick; a hit draws a direction and starts indicating if the gap is clear.
    mutating func decideLaneChanges(_ world: WorldTick, config: Config, dt: Double, rng: inout SeededGenerator) {
        let lc = config.tuning.laneChange
        let chance = min(1, max(0, lc.chancePer10Seconds * dt / 10))
        for i in cars.indices {
            guard case .idle = cars[i].phase, !cars[i].isSpinning, !cars[i].isEasing else { continue }
            guard rng.nextUnitDouble() < chance else { continue }
            let leftFirst = rng.next() & 1 == 0
            let lane = cars[i].lane
            let lanes = world.road.lanes(of: cars[i].road)
            for target in leftFirst ? [lane - 1, lane + 1] : [lane + 1, lane - 1] {
                guard lanes.indices.contains(target), lanes[target].kind == .general,
                      laneIsClear(for: cars[i], lane: target, config: config) else { continue }
                // Never into a lane that ends, once near the end of the road.
                let ref = LaneRef(road: cars[i].road, lane: target)
                if Self.laneEnds(ref, on: world.road),
                   world.road.length(of: cars[i].road) - cars[i].distance <= dropZone(of: cars[i], config: config) { continue }
                cars[i].phase = .indicating(target: target, secondsLeft: lc.indicatorBeforeSeconds)
                cars[i].state.indicator = target < lane ? .left : .right
                break
            }
        }
    }

    /// Writes poses and the public `vehicles` list (sorted by id: spawn order never reorders).
    mutating func publish(_ world: WorldTick, config: Config) {
        let dt = world.dt
        let lc = config.tuning.laneChange
        vehicles.removeAll(keepingCapacity: true)
        for i in cars.indices {
            let car = cars[i]
            let here = LaneRef(road: car.road, lane: car.lane)
            var pose = world.road.pose(on: here, atDistance: car.distance) ?? car.state.pose
            var laneRef = here
            if case .changing(let target, let progress) = car.phase {
                let there = LaneRef(road: car.road, lane: target)
                if let b = world.road.pose(on: there, atDistance: car.distance) {
                    let s = progress * progress * (3 - 2 * progress)
                    pose.position += (b.position - pose.position) * s
                }
                if progress >= lc.laneOwnershipThreshold { laneRef = there }
            }
            if car.pastDeadEnd {
                let over = car.distance - world.road.length(of: car.road)
                pose.position.x -= over * DMath.sin(pose.yaw)
                pose.position.z -= over * DMath.cos(pose.yaw)
            }
            if car.isEasing {
                let s = car.joinProgress * car.joinProgress * (3 - 2 * car.joinProgress)
                let side = car.joinOffset * (1 - s)
                pose.position.x += side * DMath.cos(pose.yaw)
                pose.position.z -= side * DMath.sin(pose.yaw)
            }
            let before = pose
            pose = Self.limitedSideways(from: cars[i].state.pose, to: pose, maxStep: Self.maxSidewaysStep(lane: here, world, lc: lc, dt: dt))
            if pose.position != before.position { SidewaysCapProbe.current?.record() }
            cars[i].state.pose = pose
            cars[i].state.lane = laneRef
            vehicles.append(cars[i].state)
        }
    }

    /// Peak of a smoothstep lane change over its duration: 1.5 x the lane width per duration.
    static let laneChangePeakFactor = 1.5
    /// Extra allowance on that peak for road bends: a lane change at the rt19 corner (249 m, seed 1) stepped 20 to 30% over the peak.
    /// T-120: the lane offset there is measured across a yaw/mitre change (the new pose uses the next piece's yaw), so the step shows
    /// extra sideways travel that is not the car's doing. 1.5 is kept (not 1.2) until a measurement along the yaw-continuous normal proves less is enough.
    static let bendAllowanceFactor = 1.5

    /// Fastest sideways step a car may show in one tick: the peak of a normal lane change with the bend allowance on top.
    static func maxSidewaysStep(lane: LaneRef, _ world: WorldTick, lc: TrafficTuning.LaneChange, dt: Double) -> Double {
        let lanes = world.road.lanes(of: lane.road)
        let width = lanes.indices.contains(lane.lane) ? lanes[lane.lane].widthMetres : 3.65
        return laneChangePeakFactor * bendAllowanceFactor * width / max(lc.durationSeconds, 1e-3) * dt
    }

    /// A move this long or longer in one tick is a placement (a spawn or a hand-over), not a step, and is left alone: 10 m. A real step
    /// is at most a few centimetres, so anything from a couple of metres (a lane jumped at a bad corner) up to this is still capped.
    static let placementMetres = 10.0

    /// Road geometry can have a corner (two straight pieces meeting at an angle) where lane lines gap or overlap; RoadNetwork mitres
    /// them (T-098) so this should never fire on the shipped route, and stays as a safety net. The sideways part of the move is capped
    /// at `maxStep` (the along-road part is kept); what is left is paid off on the following ticks. A move of `placementMetres` or more
    /// is a placement, not a step, and is left alone.
    static func limitedSideways(from old: Pose, to new: Pose, maxStep: Double) -> Pose {
        let dx = new.position.x - old.position.x, dz = new.position.z - old.position.z
        guard dx * dx + dz * dz < placementMetres * placementMetres else { return new }
        let yaw = (old.yaw + new.yaw) / 2
        let c = DMath.cos(yaw), s = DMath.sin(yaw)
        let side = dx * c - dz * s
        guard abs(side) > maxStep else { return new }
        let excess = side - (side > 0 ? maxStep : -maxStep)
        var out = new
        out.position.x -= excess * c
        out.position.z += excess * s
        return out
    }
}

/// Counts the ticks on which the sideways cap changed a car's pose. Tests install one with `SidewaysCapProbe.$current.withValue`;
/// outside a test it is nil and costs one task-local read per car per tick. It never feeds back into the simulation.
public final class SidewaysCapProbe: @unchecked Sendable {     // Sendable: the count is only touched under `lock`
    @TaskLocal public static var current: SidewaysCapProbe?
    private let lock = NSLock()
    private var value = 0
    public init() {}
    func record() { lock.lock(); value += 1; lock.unlock() }
    /// Number of capped poses recorded so far.
    public var count: Int { lock.lock(); defer { lock.unlock() }; return value }
}
