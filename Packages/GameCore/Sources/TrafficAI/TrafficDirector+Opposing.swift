// Owner: gameplay-engineer. Traffic on the opposing carriageway (GDD 9.1 item 4): where the player is alongside it.
import CoreContracts

/// A road traffic lives on this tick, and where the player is on it (or alongside it).
struct SpawnFrame: Sendable {
    var road: RoadID
    var slot: Int
    /// Metres along `road` level with the player.
    var anchor: Double
    /// +1 on the player's carriageway (ahead = larger distance), -1 on the opposing one (ahead = smaller distance).
    var direction: Double
}

/// Remembered match between the player and an opposing road, so most ticks only a short local search is needed.
struct OpposingAnchor: Sendable {
    var road: RoadID
    var slot: Int
    var distance: Double
    var valid: Bool
}

extension TrafficDirector {
    /// Widest gap between carriageway centre lines (a median or a barrier) that still counts as "beside the player".
    /// Added to the two roads' lane widths. Not in `traffic.json` (the designer may move it there).
    static let medianAllowanceMetres = 12.0
    private static let fullScanStep = 20.0
    private static let localWindow = 12.0
    private static let localStep = 2.0
    private static let rescanEveryTicks: UInt64 = 30

    /// Sum of the lane widths of `road`, cached by slot (lane widths never change while a run lasts).
    private mutating func laneWidthSum(of road: RoadID, slot: Int, _ world: WorldTick) -> Double {
        while laneWidthSums.count <= slot { laneWidthSums.append(nil) }
        if let cached = laneWidthSums[slot] { return cached }
        let sum = world.road.lanes(of: road).reduce(0) { $0 + $1.widthMetres }
        laneWidthSums[slot] = sum
        return sum
    }

    /// Rebuilds `frames`: the player's own road, then each opposing road level with the player.
    mutating func updateFrames(_ world: WorldTick, config: Config, player: TrafficObstacle?) {
        frames.removeAll(keepingCapacity: true)
        tickCounter &+= 1
        guard let player else { return }
        frames.append(SpawnFrame(road: player.road, slot: player.roadSlot, anchor: player.distance, direction: 1))
        guard let partners = config.tags.opposing[player.road], !partners.isEmpty else { return }
        let routeWidth = laneWidthSum(of: player.road, slot: player.roadSlot, world)
        for road in partners {
            let slot = slotOf(road)
            let reach = (routeWidth + laneWidthSum(of: road, slot: slot, world)) / 2 + Self.medianAllowanceMetres
            guard let anchor = matchAnchor(world, road: road, slot: slot, reach: reach) else { continue }
            frames.append(SpawnFrame(road: road, slot: slot, anchor: anchor, direction: -1))
        }
    }

    func frame(forSlot slot: Int) -> SpawnFrame? {
        for f in frames where f.slot == slot { return f }
        return nil
    }

    /// Distance along `road` level with the player, or nil when the road does not pass within `reach` of the player.
    private mutating func matchAnchor(_ world: WorldTick, road: RoadID, slot: Int, reach: Double) -> Double? {
        let p = world.player.pose.position
        let length = world.road.length(of: road)
        guard length > 0 else { return nil }
        let index = opposingAnchors.firstIndex { $0.slot == slot }
        var entry = index.map { opposingAnchors[$0] }
            ?? OpposingAnchor(road: road, slot: slot, distance: 0, valid: false)
        var best: (distance: Double, cost: Double)?
        if entry.valid {
            best = nearest(world, road, to: p, from: entry.distance - Self.localWindow, to: entry.distance + Self.localWindow,
                           step: Self.localStep, length: length)
        }
        // Full scans are staggered by slot, so several opposing roads never all scan on the same tick.
        let due = index == nil || (tickCounter &+ UInt64(slot)) % Self.rescanEveryTicks == 0
        if (best.map { $0.cost > reach * reach } ?? true), due {
            if let coarse = nearest(world, road, to: p, from: 0, to: length, step: Self.fullScanStep, length: length) {
                best = nearest(world, road, to: p, from: coarse.distance - Self.fullScanStep, to: coarse.distance + Self.fullScanStep,
                               step: Self.localStep, length: length)
            }
        }
        if let best, best.cost <= reach * reach {
            entry.distance = best.distance; entry.valid = true
        } else {
            entry.valid = false
        }
        if let index { opposingAnchors[index] = entry } else { opposingAnchors.append(entry) }
        return entry.valid ? entry.distance : nil
    }

    /// Sample of lane 0 of `road` nearest the player in the plan view, searching `lo...hi` every `step` metres.
    private func nearest(_ world: WorldTick, _ road: RoadID, to p: Vec3, from lo: Double, to hi: Double, step: Double,
                         length: Double) -> (distance: Double, cost: Double)? {
        var best: (distance: Double, cost: Double)?
        var d = max(0, lo)
        let end = min(length, hi)
        let ref = LaneRef(road: road, lane: 0)
        while d <= end {
            if let pose = world.road.pose(on: ref, atDistance: d) {
                let dx = pose.position.x - p.x, dz = pose.position.z - p.z
                let cost = dx * dx + dz * dz
                if cost < (best?.cost ?? .infinity) { best = (d, cost) }
            }
            d += step
        }
        return best
    }
}
