// Owner: gameplay-engineer (T-072). Seeing across road joints: traffic and the player on the next road ahead, or on the previous road behind.
import CoreContracts

/// Where one lane carries on at the end of its road (a road slot, a lane index), and how long its own road is.
struct JointLink: Sendable {
    var nextSlot = -1
    var nextLane = 0
    var length = 0.0
    /// How far right of the next lane's centre this lane's end lies, and the next lane's width (metres).
    var offset = 0.0
    var nextWidth = 0.0
    var nextLaneCount = 0
    var hasNext: Bool { nextSlot >= 0 }
}

extension TrafficDirector {
    /// How far past a road end a car looks for a leader (metres).
    static let lookaheadMetres = 200.0
    /// A car in an ending lane that goes slower than this counts as held (waiting for room to move over).
    static let heldBelowMps = 1.5

    /// Fills the joint table for every road slot seen so far (slots added on the way are filled too). Deterministic: slot order.
    mutating func ensureJoints(_ world: WorldTick) {
        var slot = 0
        while slot < roadSlots.count {
            while joints.count <= slot { joints.append([]); jointsReady.append(false) }
            if !jointsReady[slot] {
                let road = roadSlots[slot]
                let length = world.road.length(of: road)
                var links: [JointLink] = []
                for lane in world.road.lanes(of: road).indices {
                    var link = JointLink(length: length)
                    if let next = Self.continuation(of: LaneRef(road: road, lane: lane), on: world.road) {
                        link.nextSlot = slotOf(next.next.road)
                        link.nextLane = next.next.lane
                        link.offset = next.offset
                        let nextLanes = world.road.lanes(of: next.next.road)
                        link.nextLaneCount = nextLanes.count
                        link.nextWidth = nextLanes.indices.contains(next.next.lane) ? nextLanes[next.next.lane].widthMetres : 0
                    }
                    links.append(link)
                }
                joints[slot] = links
                jointsReady[slot] = true
            }
            slot += 1
        }
    }

    func link(slot: Int, lane: Int) -> JointLink {
        guard joints.indices.contains(slot), joints[slot].indices.contains(lane) else { return JointLink() }
        return joints[slot][lane]
    }

    /// Distance to add to `other`'s road distance to measure it on the road of a car at `slot` that is (or is going) in `lane`:
    /// 0 on the same road, the car's road length when `other` is on the road the lane carries on to, minus `other`'s road length
    /// when `other` is on a road whose lane carries on into this lane. Nil when `other` is not in this lane or one that joins it.
    func shift(slot: Int, lane: Int, otherSlot: Int, otherLanes: (Int, Int)) -> Double? {
        if otherSlot == slot { return otherLanes.0 == lane || otherLanes.1 == lane ? 0 : nil }
        let ahead = link(slot: slot, lane: lane)
        if ahead.nextSlot == otherSlot, otherLanes.0 == ahead.nextLane || otherLanes.1 == ahead.nextLane { return ahead.length }
        // Two joints ahead (a road shorter than the look-ahead).
        let ahead2 = link(slot: ahead.nextSlot, lane: ahead.nextLane)
        if ahead.hasNext, ahead2.nextSlot == otherSlot, otherLanes.0 == ahead2.nextLane || otherLanes.1 == ahead2.nextLane {
            return ahead.length + ahead2.length
        }
        return behindShift(slot: slot, lane: lane, otherSlot: otherSlot, otherLane: otherLanes.0)
            ?? (otherLanes.1 == otherLanes.0 ? nil : behindShift(slot: slot, lane: lane, otherSlot: otherSlot, otherLane: otherLanes.1))
    }

    /// `shift` for another car on a road (one or two joints) behind this one whose lane `otherLane` carries on into `lane`.
    private func behindShift(slot: Int, lane: Int, otherSlot: Int, otherLane: Int) -> Double? {
        let behind = link(slot: otherSlot, lane: otherLane)
        if behind.nextSlot == slot, behind.nextLane == lane { return -behind.length }
        guard behind.hasNext else { return nil }
        let behind2 = link(slot: behind.nextSlot, lane: behind.nextLane)
        if behind2.nextSlot == slot, behind2.nextLane == lane { return -(behind.length + behind2.length) }
        return nil
    }
}

extension TrafficDirector {
    /// Where a free-steering vehicle (the player, police) that keeps straight on past the joint will lie in the next road: its lane there and
    /// the neighbouring lane its body reaches into, if any. Traffic does not need this: it keeps to its lane (and eases over).
    func projection(slot: Int, lane: Int, lateral: Double, halfWidth: Double) -> (slot: Int, a: Int, b: Int)? {
        let link = link(slot: slot, lane: lane)
        guard link.hasNext else { return nil }
        let side = lateral + link.offset
        var other = link.nextLane
        if abs(side) + halfWidth > link.nextWidth / 2 {
            let n = link.nextLane + (side > 0 ? 1 : -1)
            if n >= 0, n < link.nextLaneCount { other = n }
        }
        return (link.nextSlot, link.nextLane, other)
    }
}
