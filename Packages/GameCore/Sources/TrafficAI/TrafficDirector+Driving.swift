// Owner: gameplay-engineer. Following, movement and obstacle gathering (R-TRF-4, R-TRF-6).
import CoreContracts

extension TrafficDirector {
    /// Locates the player and police on the road so traffic can keep gaps to them.
    mutating func gatherObstacles(_ world: WorldTick, police: [VehicleState], config: Config) {
        obstacles.removeAll(keepingCapacity: true)
        let tolerance = config.tuning.laneChange.neverIntoPlayerWithinMetres
        if let o = obstacle(for: world.player, isPlayer: true, world: world, tolerance: tolerance) { obstacles.append(o) }
        for unit in police {
            if let o = obstacle(for: unit, isPlayer: false, world: world, tolerance: tolerance) { obstacles.append(o) }
        }
    }

    private mutating func obstacle(for vehicle: VehicleState, isPlayer: Bool, world: WorldTick, tolerance: Double) -> TrafficObstacle? {
        guard let loc = world.road.locate(vehicle.pose.position, maxDistance: tolerance) else { return nil }
        var other: Int?
        let lanes = world.road.lanes(of: loc.lane.road)
        if lanes.indices.contains(loc.lane.lane) {
            let reach = abs(loc.lateralOffset) + vehicle.size.y / 2
            if reach > lanes[loc.lane.lane].widthMetres / 2 {
                let neighbour = loc.lane.lane + (loc.lateralOffset > 0 ? 1 : -1)
                if lanes.indices.contains(neighbour) { other = neighbour }
            }
        }
        return TrafficObstacle(road: loc.lane.road, roadSlot: slotOf(loc.lane.road), lane: loc.lane.lane, otherLane: other, distance: loc.distance,
                               length: vehicle.size.x, speed: vehicle.speedMps, isPlayer: isPlayer,
                               lateral: loc.lateralOffset, halfWidth: vehicle.size.y / 2)
    }

    /// Bumper-to-bumper gap and speed of the nearest thing ahead of car `i` in `lane`, if any.
    /// Hot path (every car, every tick): scans forward through the distance-sorted scratch list, so it looks at a
    /// few neighbours instead of every vehicle. Needs `fillScratch()` first.
    func leader(ofCar i: Int, in lane: Int) -> (gap: Double, speed: Double)? {
        let me = scratch[i]
        let front = me.distance + me.length / 2
        var bestGap = Double.infinity
        var bestSpeed = 0.0
        var k = rank[i] + 1
        while k < order.count {
            let other = scratch[order[k]]
            // Centres only grow from here; a leader further away cannot be closer unless it is longer than the best.
            if other.distance - maxHalfLength >= front + bestGap { break }
            if other.slot == me.slot, other.distance > me.distance, other.lanes.0 == lane || other.lanes.1 == lane {
                let gap = other.distance - other.length / 2 - front
                if gap < bestGap { bestGap = gap; bestSpeed = other.speed }
            }
            k += 1
        }
        // Across the joint: whatever is on the road this lane carries on to counts as ahead, too.
        let next = link(slot: me.slot, lane: lane)
        // A free-steering vehicle (player, police) beside this car's way on, or about to be alongside it: it counts as ahead, so the
        // car slows instead of closing in on its side where the lanes shift.
        // `after`: the road a joint further on (a road shorter than the look-ahead).
        let after = next.hasNext ? link(slot: next.nextSlot, lane: next.nextLane) : JointLink()
        if next.hasNext {
            for o in obstacles {
                // On this car's road the player projects onto `next`; on the road after it (road distances shifted by this road's length) onto `after`.
                let sameRoad = o.roadSlot == me.slot
                guard sameRoad || (after.hasNext && o.roadSlot == next.nextSlot) else { continue }
                let own = sameRoad ? next : after
                let shift = sameRoad ? 0 : next.length
                guard o.distance + Self.lookaheadMetres > own.length,
                      let p = projection(slot: o.roadSlot, lane: o.lane, lateral: o.lateral, halfWidth: o.halfWidth) else { continue }
                let target = sameRoad ? next : after
                guard p.slot == target.nextSlot, p.a == target.nextLane || p.b == target.nextLane,
                      o.distance + shift > me.distance - (me.length + o.length) / 2 else { continue }
                let gap = o.distance + shift - o.length / 2 - front
                if gap < bestGap { bestGap = gap; bestSpeed = o.speed }
            }
        }
        if next.hasNext, front + Self.lookaheadMetres > next.length {
            k = 0
            while k < order.count {
                let other = scratch[order[k]]
                let d = other.distance + next.length
                if d - maxHalfLength >= front + bestGap || d - maxHalfLength > front + Self.lookaheadMetres { break }
                if other.slot == next.nextSlot, other.lanes.0 == next.nextLane || other.lanes.1 == next.nextLane {
                    let gap = d - other.length / 2 - front
                    if gap < bestGap { bestGap = gap; bestSpeed = other.speed }
                }
                k += 1
            }
        }
        // A road shorter than the look-ahead: look across a second joint too (rare, so the extra scan costs nothing in the usual case).
        if after.hasNext, front + Self.lookaheadMetres > next.length + after.length {
            let total = next.length + after.length
            k = 0
            while k < order.count {
                let other = scratch[order[k]]
                let d = other.distance + total
                if d - maxHalfLength >= front + bestGap || d - maxHalfLength > front + Self.lookaheadMetres { break }
                if other.slot == after.nextSlot, other.lanes.0 == after.nextLane || other.lanes.1 == after.nextLane {
                    let gap = d - other.length / 2 - front
                    if gap < bestGap { bestGap = gap; bestSpeed = other.speed }
                }
                k += 1
            }
        }
        return bestGap == .infinity ? nil : (bestGap, bestSpeed)
    }

    func desiredSpeed(of car: TrafficCar, _ world: WorldTick, config: Config) -> Double {
        let factors = config.tuning.laneSpeedFactorOfLimit
        let factor = factors[min(car.lane, factors.count - 1)]
        let limit = Double(world.road.speedLimitMph(on: car.road, atDistance: car.distance)) * config.mphToMps
        return limit * factor * (1 + car.jitter)
    }

    /// Looks up the signal at the end of the car's lane (cached on the car; the lane's signal never changes).
    func refreshStop(_ car: inout TrafficCar, _ world: WorldTick) {
        if let stop = world.road.signal(controlling: LaneRef(road: car.road, lane: car.lane)) {
            car.stopSignal = stop.id; car.stopLineDistance = stop.stopLineDistance
        } else {
            car.stopSignal = nil
        }
    }

    /// A signal the car has to stop for: the bumper-to-line gap, the brake rate the stop may use and where the signal sits in `WorldTick.signals`.
    struct SignalStop: Sendable {
        var gap: Double
        var brakeMps2: Double
        var signalIndex: Int
    }

    /// The stop the car has to make for its signal, else nil. Red and red-amber stop; amber stops only if the car can do it at
    /// the comfortable brake rate (and then brakes no harder than that, GDD "comfortable"); a car that cannot stop even at the
    /// hard brake rate goes on. `desiredSpeed` lets far lines be skipped: a line that far away cannot slow the car this tick.
    func gapToRedSignal(of car: TrafficCar, _ world: WorldTick, config: Config, desiredSpeed: Double = .infinity) -> SignalStop? {
        guard let id = car.stopSignal else { return nil }
        let gap = car.stopLineDistance - (car.distance + car.length / 2)
        guard gap > 0 else { return nil }
        let f = config.tuning.following
        let v = car.state.speedMps
        // The stop target is (gap - minGap - v*headway) / headway; it only binds below the desired speed.
        if gap >= f.minGapMetres + (v + desiredSpeed) * f.timeHeadwaySeconds { return nil }
        var aspect = SignalState.Aspect.green
        var index = car.signalIndex
        if world.signals.indices.contains(index), world.signals[index].id == id {
            aspect = world.signals[index].aspect
        } else {
            index = -1
            for k in world.signals.indices where world.signals[k].id == id { aspect = world.signals[k].aspect; index = k; break }
        }
        switch aspect {
        case .green: return nil
        case .amber:
            return gap >= v * v / (2 * f.comfortableBrakeMps2) ? SignalStop(gap: gap, brakeMps2: f.comfortableBrakeMps2, signalIndex: index) : nil
        case .red, .redAmber:
            return gap >= v * v / (2 * f.maxBrakeMps2) ? SignalStop(gap: gap, brakeMps2: f.maxBrakeMps2, signalIndex: index) : nil
        }
    }

    /// Decides each car's new speed from the tick-start snapshot, then applies all at once.
    mutating func updateSpeeds(_ world: WorldTick, config: Config, dt: Double) {
        let f = config.tuning.following
        newSpeeds.removeAll(keepingCapacity: true)
        fillScratch()
        for i in cars.indices {
            let car = cars[i]
            let desired = car.isSpinning ? 0 : desiredSpeed(of: car, world, config: config)
            var target = desired
            var brake = f.maxBrakeMps2
            if !car.isSpinning {
                var lead = leader(ofCar: i, in: car.lane)
                if let target2 = car.movingTarget, let l2 = leader(ofCar: i, in: target2), l2.gap < (lead?.gap ?? .infinity) { lead = l2 }
                if let lead {
                    // Time-headway law: hold `minGap + v * headway` behind the leader.
                    let wanted = f.minGapMetres + car.state.speedMps * f.timeHeadwaySeconds
                    target = min(target, max(0, lead.speed + (lead.gap - wanted) / f.timeHeadwaySeconds))
                }
                if let stop = gapToRedSignal(of: car, world, config: config, desiredSpeed: desired) {
                    cars[i].signalIndex = stop.signalIndex
                    // A stop line is a parked leader: hold `minGap + v * headway` short of it.
                    let wanted = f.minGapMetres + car.state.speedMps * f.timeHeadwaySeconds
                    let forSignal = max(0, (stop.gap - wanted) / f.timeHeadwaySeconds)
                    // On amber the stop is a choice, so it never uses more than the comfortable brake.
                    if forSignal < target { target = forSignal; brake = stop.brakeMps2 }
                }
            }
            if car.laneEnds, car.escapeLane != nil, car.movingTarget == nil, !car.isSpinning {
                // A lane that ends is a parked leader at the end of the road: hold `minGap + v * headway` short of it until there is room to move over.
                let gap = world.road.length(of: car.road) - (car.distance + car.length / 2)
                let wanted = f.minGapMetres + car.state.speedMps * f.timeHeadwaySeconds
                target = min(target, max(0, (gap - wanted) / f.timeHeadwaySeconds))
            }
            let v = car.state.speedMps
            let dv = min(max(target - v, -brake * dt), f.accelMps2 * dt)
            newSpeeds.append(max(0, v + dv))
        }
    }

    /// True while the player's body is within `playerBesideMarginMetres` of this car's body and on the side it is easing towards, whichever road or side road it is on. A car easing out a joint
    /// offset waits for the player to pass instead of sliding sideways into it (T-101: at the rt14 joint a lorry eased 1.2 m sideways into a
    /// player turning off onto a side road beside it, leaving 2.25 m between the two centre lines).
    static let playerBesideMarginMetres = 1.0

    static func playerBeside(_ car: TrafficCar, _ player: VehicleState) -> Bool {
        let yaw = car.state.pose.yaw
        let dx = player.pose.position.x - car.state.pose.position.x, dz = player.pose.position.z - car.state.pose.position.z
        let along = -dx * DMath.sin(yaw) - dz * DMath.cos(yaw)
        let side = dx * DMath.cos(yaw) - dz * DMath.sin(yaw)
        // The player's own extent along the car's axes (it may be angled), as the larger of its length and width.
        let reach = max(player.size.x, player.size.y) / 2
        // Only a player on the side the car is easing towards (`joinOffset` is to the right, so the car moves left, and the other way round).
        guard side * car.joinOffset < 0 else { return false }
        return abs(along) < (car.length + player.size.x) / 2 + playerBesideMarginMetres
            && abs(side) < car.state.size.y / 2 + reach + playerBesideMarginMetres
    }

    /// Integrates speed, steps spin and lane-change timers, hops to the next road at a road end.
    mutating func move(_ world: WorldTick, config: Config, dt: Double) {
        let lc = config.tuning.laneChange
        for i in cars.indices {
            let old = cars[i].state.speedMps
            let v = newSpeeds[i]
            cars[i].state.speedMps = v
            cars[i].distance += v * dt
            cars[i].state.lights = v < old - 1e-9 ? [.brake] : []
            cars[i].heldSeconds = cars[i].laneEnds && v < Self.heldBelowMps ? cars[i].heldSeconds + dt : 0
            cars[i].waitedLong = cars[i].heldSeconds >= lc.indicatorBeforeSeconds + lc.durationSeconds
            if cars[i].isEasing, !Self.playerBeside(cars[i], world.player) {
                cars[i].joinProgress = min(1, cars[i].joinProgress + dt / cars[i].joinSeconds)
                if !cars[i].isEasing { cars[i].joinOffset = 0 }
            }
            if cars[i].isSpinning {
                cars[i].spinSecondsLeft = max(0, cars[i].spinSecondsLeft - dt)
                if !cars[i].isSpinning {
                    cars[i].state.spinning = false
                    cars[i].state.indicator = .none
                }
                continue
            }
            switch cars[i].phase {
            case .idle: break
            case .indicating(let target, let left):
                if left - dt > 0 {
                    cars[i].phase = .indicating(target: target, secondsLeft: left - dt)
                } else if laneIsClear(for: cars[i], lane: target, config: config, braking: cars[i].waitedLong) {
                    cars[i].phase = .changing(target: target, progress: 0)
                } else {
                    cars[i].phase = .idle
                    cars[i].state.indicator = .none
                }
            case .changing(let target, let progress):
                let next = progress + dt / lc.durationSeconds
                if next >= 1 {
                    cars[i].lane = target
                    refreshStop(&cars[i], world)
                    refreshJoint(&cars[i], world)
                    cars[i].phase = .idle
                    cars[i].state.indicator = .none
                } else {
                    cars[i].phase = .changing(target: target, progress: next)
                }
            }
        }
    }
}

extension TrafficDirector {
    /// Flat copy of everything a car can follow (traffic, player, police) with the lanes it occupies.
    mutating func fillScratch() {
        scratch.removeAll(keepingCapacity: true)
        for car in cars {
            scratch.append(.init(id: car.state.id, slot: car.roadSlot, lanes: (car.lane, car.movingTarget ?? car.yieldTarget ?? car.lane),
                                 distance: car.distance, length: car.length, speed: car.state.speedMps))
        }
        for o in obstacles {
            scratch.append(.init(id: .player, slot: o.roadSlot, lanes: (o.lane, o.otherLane ?? o.lane),
                                 distance: o.distance, length: o.length, speed: o.speed,
                                 proj: projection(slot: o.roadSlot, lane: o.lane, lateral: o.lateral, halfWidth: o.halfWidth)))
        }
        // Sort indices by distance (index breaks ties) and remember each entry's place in that order.
        var sorted = order
        sorted.removeAll(keepingCapacity: true)
        sorted.append(contentsOf: 0..<scratch.count)
        let s = scratch
        sorted.sort { (s[$0].distance, $0) < (s[$1].distance, $1) }
        order = sorted
        rank.removeAll(keepingCapacity: true)
        rank.append(contentsOf: repeatElement(0, count: scratch.count))
        maxHalfLength = 0
        for (place, index) in order.enumerated() {
            rank[index] = place
            maxHalfLength = max(maxHalfLength, scratch[index].length / 2)
        }
    }
}
