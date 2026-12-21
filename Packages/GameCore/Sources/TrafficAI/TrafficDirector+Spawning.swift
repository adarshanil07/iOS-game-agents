// Owner: gameplay-engineer. Spawn and despawn rules (R-TRF-1...3).
import Foundation
import CoreContracts

extension TrafficDirector {
    /// True if any of the vehicle's centre, nose or tail lies inside the player's view cone (R-TRF-2).
    func isVisible(position: Vec3, yaw: Double, length: Double, in cone: ViewCone) -> Bool {
        let forward = Vec2(-DMath.sin(yaw), -DMath.cos(yaw))
        let half = length / 2
        for offset in [-half, 0, half] {
            let p = Vec2(position.x + forward.x * offset, position.z + forward.y * offset)
            let d = p - Plan.xz(cone.apex)
            let dist = (d.x * d.x + d.y * d.y).squareRoot()
            if dist > cone.rangeMetres { continue }
            if dist == 0 { return true }
            let axis = Vec2(-DMath.sin(cone.yaw), -DMath.cos(cone.yaw))
            if (d.x * axis.x + d.y * axis.y) >= DMath.cos(cone.halfAngleRadians) * dist { return true }
        }
        return false
    }

    /// Removes cars that left the road, fell too far behind, or ran ahead out of sight; hops to a successor road.
    mutating func despawn(_ world: WorldTick, config: Config, events: inout [GameEvent]) {
        let t = config.tuning
        let playerXZ = world.player.pose.position
        var keep = 0
        for i in cars.indices {
            var car = cars[i]
            var remove = false
            let roadLength = world.road.length(of: car.road)
            if car.distance > roadLength {
                if !carryOn(&car, roadLength: roadLength, world, config: config) {
                    // No road to carry on to: the car drives on past the end until it is out of the player's view, so it never vanishes in sight.
                    car.pastDeadEnd = true
                    remove = !isVisible(position: car.state.pose.position, yaw: car.state.pose.yaw, length: car.length, in: world.view)
                }
            }
            if !remove {
                if let frame = frame(forSlot: car.roadSlot) {
                    // Positive = ahead of the player, whichever way the road runs.
                    let relative = frame.direction * (car.distance - frame.anchor)
                    if relative < -t.despawnBehindMetres {
                        remove = true
                    } else if relative > t.spawnAheadMaxMetres {
                        remove = !isVisible(position: car.state.pose.position, yaw: car.state.pose.yaw,
                                            length: car.length, in: world.view)
                    }
                } else {
                    // On a road the player has left behind: go once far away and out of sight.
                    let dx = car.state.pose.position.x - playerXZ.x, dz = car.state.pose.position.z - playerXZ.z
                    let far = t.spawnAheadMaxMetres + t.despawnBehindMetres
                    if dx * dx + dz * dz > far * far {
                        remove = !isVisible(position: car.state.pose.position, yaw: car.state.pose.yaw,
                                            length: car.length, in: world.view)
                    }
                }
            }
            if remove {
                events.append(.vehicleDespawned(car.state.id))
            } else {
                cars[keep] = car
                keep += 1
            }
        }
        cars.removeLast(cars.count - keep)
    }

    /// One spawn attempt per tick while below the density target and `maxActiveVehicles`.
    mutating func spawn(_ world: WorldTick, config: Config, frame: SpawnFrame, ids: inout VehicleIDAllocator,
                        rng: inout SeededGenerator, events: inout [GameEvent]) {
        let t = config.tuning
        guard cars.count < t.maxActiveVehicles else { return }
        if world.road.routePosition(of: world.player.pose.position)?.onSideRoad == true { return }
        let road = frame.road
        let dir = frame.direction
        let general = world.road.lanes(of: road).indices.filter { world.road.lanes(of: road)[$0].kind == .general }
        let roadLength = world.road.length(of: road)
        guard !general.isEmpty, roadLength > 0 else { return }

        // Density target for the stretch around the player (R-TRF-1).
        let edgeAhead = frame.anchor + dir * t.spawnAheadMaxMetres, edgeBehind = frame.anchor - dir * t.spawnBehindMetres
        let lo = max(0, min(edgeAhead, edgeBehind))
        let hi = min(roadLength, max(edgeAhead, edgeBehind))
        let density = t.densityVehiclesPerLaneKm[config.tags.roadClass(road).rawValue] ?? 0
        let target = Int(density * Double(general.count) * max(0, hi - lo) / 1000)
        let present = cars.reduce(0) { $0 + ($1.road == road && $1.distance >= lo && $1.distance <= hi ? 1 : 0) }
        guard present < target else { return }

        // All draws up front in a fixed order, so a rejected attempt costs the same as an accepted one.
        let uSide = rng.nextUnitDouble(), uPos = rng.nextUnitDouble(), uLane = rng.next()
        let uType = rng.nextUnitDouble(), uJitter = rng.nextUnitDouble()

        let aheadSpan = t.spawnAheadMaxMetres - t.spawnAheadMinMetres
        let total = aheadSpan + t.spawnBehindMetres
        guard total > 0 else { return }
        let distance = uSide * total < aheadSpan
            ? frame.anchor + dir * (t.spawnAheadMinMetres + uPos * aheadSpan)
            : frame.anchor - dir * t.spawnBehindMetres
        guard distance >= 0, distance <= roadLength else { return }
        let lane = general[Int(uLane % UInt64(general.count))]

        let isBusRoute = config.tags.busRoutes.contains(road)
        let allowed = config.mix.filter { !($0.type == "bus" && t.busOnlyOnBusRoutes && !isBusRoute) }
        let weightSum = allowed.reduce(0) { $0 + $1.weight }
        guard weightSum > 0 else { return }
        var pick = uType * weightSum
        var type = allowed[allowed.count - 1].type
        for entry in allowed {
            if pick < entry.weight { type = entry.type; break }
            pick -= entry.weight
        }
        guard let size = config.sizes[type],
              let pose = world.road.pose(on: LaneRef(road: road, lane: lane), atDistance: distance) else { return }
        if t.spawnOutOfPlayerViewOnly,
           isVisible(position: pose.position, yaw: pose.yaw, length: size.x, in: world.view) { return }

        var car = TrafficCar(
            state: VehicleState(id: .player, kind: .traffic(type: type), pose: pose, speedMps: 0, steerAngle: 0,
                                lane: LaneRef(road: road, lane: lane), indicator: .none, lights: [], spinning: false, size: size),
            road: road, roadSlot: slotOf(road), lane: lane, distance: distance, jitter: (uJitter * 2 - 1) * t.perVehicleSpeedJitterFraction)
        let speed = desiredSpeed(of: car, world, config: config)
        guard hasRoom(at: car, speed: speed, config: config) else { return }
        car.state.speedMps = speed
        refreshStop(&car, world)
        refreshJoint(&car, world)
        // Never appear in a lane that ends inside its drop zone: there is no room left to move over, and it would carry on into the
        // lane beside it (T-101). It appears in the lane that carries on instead, if there is room there.
        if startsInDeadLane(car, roadLength: roadLength, config: config) {
            guard let escape = car.escapeLane, let moved = world.road.pose(on: LaneRef(road: road, lane: escape), atDistance: distance) else { return }
            // The relocated pose must stay out of the player's view as well, or the car would pop in (R-TRF-2).
            if t.spawnOutOfPlayerViewOnly, isVisible(position: moved.position, yaw: moved.yaw, length: size.x, in: world.view) { return }
            car.lane = escape
            car.state.pose = moved
            car.state.lane = LaneRef(road: road, lane: escape)
            guard hasRoom(at: car, speed: speed, config: config) else { return }
            refreshStop(&car, world)
            refreshJoint(&car, world)
        }
        car.state.id = ids.allocate()
        cars.append(car)
        events.append(.vehicleSpawned(car.state.id))
    }

    /// A car whose lane ends and whose road end is already inside the share `flowM2.deadLaneSpawnFraction` of its drop zone has no room left to
    /// move over (T-101); such a spawn is placed in the continuing lane instead. Whole zone (1.0) starved the queue in the lane that stays.
    func startsInDeadLane(_ car: TrafficCar, roadLength: Double, config: Config) -> Bool {
        car.laneEnds && roadLength - car.distance - car.length / 2 <= config.tuning.flowM2.deadLaneSpawnFraction * dropZone(of: car, config: config)
    }

    /// Time-headway room around a new car, so it never appears inside or right behind another vehicle. Cars on the road this lane
    /// carries on to (or comes from) count too: a joint is no gap (T-101: two spawns either side of a joint used to overlap).
    func hasRoom(at car: TrafficCar, speed: Double, config: Config) -> Bool {
        let f = config.tuning.following
        for other in cars {
            guard let shift = shift(slot: car.roadSlot, lane: car.lane, otherSlot: other.roadSlot, otherLanes: (other.lane, other.movingTarget ?? other.lane)) else { continue }
            let gap = abs(other.distance + shift - car.distance) - (other.length + car.length) / 2
            if gap < f.minGapMetres + f.timeHeadwaySeconds * max(speed, other.state.speedMps) { return false }
        }
        for o in obstacles {
            guard let shift = shift(slot: car.roadSlot, lane: car.lane, otherSlot: o.roadSlot, otherLanes: (o.lane, o.otherLane ?? o.lane)) else { continue }
            let gap = abs(o.distance + shift - car.distance) - (o.length + car.length) / 2
            if gap < f.minGapMetres + f.timeHeadwaySeconds * max(speed, o.speed) { return false }
        }
        return true
    }
}
