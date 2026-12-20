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
            cars[i].state.pose = pose
            cars[i].state.lane = laneRef
            vehicles.append(cars[i].state)
        }
    }
}
