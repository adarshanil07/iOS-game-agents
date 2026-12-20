// Owner: gameplay-engineer (T-063). Road joints: which lane a car carries on in, lanes that end, and easing out any sideways offset.
import Foundation
import CoreContracts

extension TrafficDirector {
    /// Where a lane carries on at the end of its road: the successor whose start is nearest, and how far to the right of that
    /// lane's centre the old lane's end is (metres). Nil when nothing starts within a lane and a half of the end (side roads, dead ends).
    /// The nearest wins by geometry, never by list order; a difference under `tie` goes to the first one listed (link order is data order).
    static func continuation(of lane: LaneRef, on road: any RoadQuerying) -> (next: LaneRef, offset: Double)? {
        let tie = 0.1
        guard let end = road.pose(on: lane, atDistance: road.length(of: lane.road)) else { return nil }
        let lanes = road.lanes(of: lane.road)
        guard lanes.indices.contains(lane.lane) else { return nil }
        var best: (next: LaneRef, offset: Double)?
        var bestDistance = Double.infinity
        let limit = 1.5 * lanes[lane.lane].widthMetres
        for candidate in road.successors(of: lane) {
            guard let start = road.pose(on: candidate, atDistance: 0) else { continue }
            let dx = end.position.x - start.position.x, dz = end.position.z - start.position.z
            let distance = (dx * dx + dz * dz).squareRoot()
            // A road that leaves at an angle (a side road) is no carry-on: heading within about 30 degrees.
            var turn = start.yaw - end.yaw
            while turn > Double.pi { turn -= 2 * Double.pi }
            while turn < -Double.pi { turn += 2 * Double.pi }
            guard abs(turn) <= 0.5, distance <= limit, distance < bestDistance - tie || best == nil else { continue }
            bestDistance = distance
            best = (candidate, dx * DMath.cos(start.yaw) - dz * DMath.sin(start.yaw))
        }
        return best
    }

    /// True when another general lane of the road carries on to the same lane and is lined up better (the lower lane on a tie).
    static func laneEnds(_ lane: LaneRef, on road: any RoadQuerying) -> Bool {
        let tie = 0.1
        guard let mine = continuation(of: lane, on: road) else { return false }
        let lanes = road.lanes(of: lane.road)
        for k in lanes.indices where k != lane.lane && lanes[k].kind == .general {
            guard let other = continuation(of: LaneRef(road: lane.road, lane: k), on: road), other.next == mine.next else { continue }
            let a = abs(other.offset), b = abs(mine.offset)
            if a < b - tie || (abs(a - b) <= tie && k < lane.lane) { return true }
        }
        return false
    }

    /// The neighbour of an ending lane to move into: the general lane that carries on, best lined up (the lower one on a tie).
    static func escapeLane(from lane: LaneRef, on road: any RoadQuerying) -> Int? {
        let lanes = road.lanes(of: lane.road)
        var best: (lane: Int, offset: Double)?
        for k in [lane.lane - 1, lane.lane + 1] where lanes.indices.contains(k) && lanes[k].kind == .general {
            let ref = LaneRef(road: lane.road, lane: k)
            guard let c = continuation(of: ref, on: road), !laneEnds(ref, on: road) else { continue }
            if best == nil || abs(c.offset) < abs(best!.offset) - 0.1 { best = (k, c.offset) }
        }
        return best?.lane
    }

    /// Looks up whether the car's lane ends (cached on the car; redone when the car joins a road or changes lane).
    func refreshJoint(_ car: inout TrafficCar, _ world: WorldTick) {
        let ref = LaneRef(road: car.road, lane: car.lane)
        car.laneEnds = Self.laneEnds(ref, on: world.road)
        car.escapeLane = car.laneEnds ? Self.escapeLane(from: ref, on: world.road) : nil
    }

    /// How far before its road ends a car in a lane that ends starts looking for room to move over: time for three tries
    /// (indicator and move, at its speed), plus the gaps. Cars slow down only for the last stretch (`updateSpeeds`).
    func dropZone(of car: TrafficCar, config: Config) -> Double {
        let lc = config.tuning.laneChange
        return 3 * car.state.speedMps * (lc.indicatorBeforeSeconds + lc.durationSeconds) + lc.minGapAheadMetres + car.length
    }

    /// Moves `car` onto the next road at a joint. Its position does not jump: the sideways gap to the new lane's centre is kept
    /// and eased out over the time a normal lane change takes for that distance. Returns false when there is no road to carry on to.
    mutating func carryOn(_ car: inout TrafficCar, roadLength: Double, _ world: WorldTick, config: Config) -> Bool {
        let lc = config.tuning.laneChange
        var lane = car.lane
        if case .changing(let target, let progress) = car.phase, progress >= lc.laneOwnershipThreshold { lane = target }
        guard let next = Self.continuation(of: LaneRef(road: car.road, lane: lane), on: world.road) else { return false }
        car.distance -= roadLength
        car.road = next.next.road
        car.roadSlot = slotOf(next.next.road)
        car.lane = next.next.lane
        car.phase = .idle
        car.state.indicator = .none
        var offset = 0.0
        if let to = world.road.pose(on: next.next, atDistance: car.distance) {
            let dx = car.state.pose.position.x - to.position.x, dz = car.state.pose.position.z - to.position.z
            offset = dx * DMath.cos(to.yaw) - dz * DMath.sin(to.yaw)
        }
        let width = world.road.lanes(of: next.next.road)[next.next.lane].widthMetres
        if abs(offset) > 0.02, width > 0, lc.durationSeconds > 0 {
            car.joinOffset = offset
            car.joinProgress = 0
            car.joinSeconds = lc.durationSeconds * min(1, abs(offset) / width)
        } else {
            car.joinOffset = 0
            car.joinProgress = 1
        }
        refreshStop(&car, world)
        refreshJoint(&car, world)
        return true
    }

    /// Cars in a lane that ends move over when there is room, once inside `dropZone`. No random draws.
    mutating func moveOutOfEndingLanes(_ world: WorldTick, config: Config) {
        let lc = config.tuning.laneChange
        for i in cars.indices where cars[i].laneEnds {
            guard case .idle = cars[i].phase, !cars[i].isSpinning, !cars[i].isEasing, let escape = cars[i].escapeLane else { continue }
            let remaining = world.road.length(of: cars[i].road) - cars[i].distance - cars[i].length / 2
            guard remaining <= dropZone(of: cars[i], config: config), laneIsClear(for: cars[i], lane: escape, config: config, braking: cars[i].waitedLong) else { continue }
            cars[i].phase = .indicating(target: escape, secondsLeft: lc.indicatorBeforeSeconds)
            cars[i].state.indicator = escape < cars[i].lane ? .left : .right
        }
    }
}
