// Owner: gameplay-engineer. Position <-> lane queries. Allocation-free.
import CoreContracts

/// Best match of a point against the road surfaces.
struct Candidate {
    var seg: Int
    /// Clamped distance along the segment.
    var u: Double
    /// Signed offset from the centre line, positive = right of travel.
    var s: Double
    var lane: Int
    var cost: Double
}

extension RoadGraph {
    /// Nearest drivable surface to the point: smallest lane-centre offset plus height difference.
    /// Accepts points up to `maxDistance` metres outside the road area (or beyond a road end).
    func nearest(_ x: Double, _ y: Double, _ z: Double, maxDistance: Double, routeOnly: Bool) -> Candidate? {
        guard let r = roadGrid.cells(minX: x - maxDistance, minZ: z - maxDistance, maxX: x + maxDistance, maxZ: z + maxDistance) else { return nil }
        var best: Candidate?
        var bestCost = Double.infinity
        let limit2 = maxDistance * maxDistance
        for row in r.r0...r.r1 {
            for col in r.c0...r.c1 {
                let cell = row * roadGrid.cols + col
                var k = Int(roadGrid.starts[cell]); let end = Int(roadGrid.starts[cell + 1])
                while k < end {
                    let si = Int(roadGrid.items[k]); k += 1
                    let seg = segments[si]
                    if routeOnly && !seg.isRoute { continue }
                    let px = x - seg.ax, pz = z - seg.az
                    let along = px * seg.dx + pz * seg.dz
                    let u = Swift.min(Swift.max(along, 0), seg.usable)
                    let vx = px - seg.dx * u, vz = pz - seg.dz * u
                    let s = vx * -seg.dz + vz * seg.dx            // right of travel = (-dz, dx)
                    let e = along - u
                    let out = outside(seg, s, seg.cum + u)
                    if out * out + e * e > limit2 { continue }
                    let t = seg.len > 0 ? u / seg.len : 0
                    let dy = y - (seg.ay + (seg.by - seg.ay) * t)
                    var lane = 0, lat = Double.infinity
                    let base = Int(seg.laneStart)
                    for l in 0..<Int(seg.laneCount) {
                        let d = abs(s - laneOffsets[base + l])
                        if d < lat { lat = d; lane = l }
                    }
                    let cost = lat * lat + e * e + dy * dy
                    if cost < bestCost { bestCost = cost; best = Candidate(seg: si, u: u, s: s, lane: lane, cost: cost) }
                }
            }
        }
        return best
    }

    /// Distance beyond the drivable edges at `distance` along the road (zero inside), including the start taper.
    @inline(__always)
    func outside(_ seg: Segment, _ s: Double, _ distance: Double) -> Double {
        guard let taper = seg.taper else { return Swift.max(0, Swift.max(s - seg.rightEdge, seg.leftEdge - s)) }
        let edges = DrivableEdges(width: seg.width, taper: taper, atDistance: distance)
        return Swift.max(0, Swift.max(s - edges.right, edges.left - s))
    }

    /// Outward normal of an angled taper edge if the nearest drivable surface to `position` has a taper there.
    /// Surfaces are ranked by distance to the surface itself, not to a lane centre; a taper wins ties within 0.05 m.
    public func taperNormal(near position: Vec3, maxDistance: Double) -> Vec2? {
        let x = position.x, z = position.z
        guard let r = roadGrid.cells(minX: x - maxDistance, minZ: z - maxDistance, maxX: x + maxDistance, maxZ: z + maxDistance) else { return nil }
        var best = Double.infinity
        var bestTaper: Vec2?
        let limit2 = maxDistance * maxDistance
        for row in r.r0...r.r1 {
            for col in r.c0...r.c1 {
                let cell = row * roadGrid.cols + col
                var k = Int(roadGrid.starts[cell]); let end = Int(roadGrid.starts[cell + 1])
                while k < end {
                    let seg = segments[Int(roadGrid.items[k])]; k += 1
                    let px = x - seg.ax, pz = z - seg.az
                    let along = px * seg.dx + pz * seg.dz
                    let u = Swift.min(Swift.max(along, 0), seg.usable)
                    let s = (px - seg.dx * u) * -seg.dz + (pz - seg.dz * u) * seg.dx
                    let e = along - u
                    let t = seg.len > 0 ? u / seg.len : 0
                    if abs(position.y - (seg.ay + (seg.by - seg.ay) * t)) > 3 { continue }
                    let out = outside(seg, s, seg.cum + u)
                    let d2 = out * out + e * e
                    if d2 > limit2 { continue }
                    let d = d2.squareRoot()
                    var normal: Vec2?
                    if let taper = seg.taper, seg.cum + u < taper.lengthMetres {
                        let edges = DrivableEdges(width: seg.width, taper: taper, atDistance: seg.cum + u)
                        normal = edges.outwardNormal(onRight: s > 0, forward: Vec2(seg.dx, seg.dz))
                    }
                    if d < best - 0.05 {
                        best = d; bestTaper = normal
                    } else if d <= best + 0.05 {
                        if bestTaper == nil { bestTaper = normal }
                        best = Swift.min(best, d)
                    }
                }
            }
        }
        return bestTaper
    }

    public func locate(_ position: Vec3, maxDistance: Double) -> RoadLocation? {
        guard let c = nearest(position.x, position.y, position.z, maxDistance: maxDistance, routeOnly: false) else { return nil }
        let seg = segments[c.seg]
        let record = records[Int(seg.road)]
        let centre = laneOffsets[Int(seg.laneStart) + c.lane]
        return RoadLocation(lane: LaneRef(road: record.id, lane: c.lane), distance: seg.cum + c.u, lateralOffset: c.s - centre)
    }

    public func pose(on lane: LaneRef, atDistance distance: Double) -> Pose? {
        guard let i = roadIndex[lane.road], lane.lane >= 0, lane.lane < records[i].lanes.count else { return nil }
        let rec = records[i]
        let d = Swift.min(Swift.max(distance, 0), rec.length)
        // Binary search the last segment starting at or before d.
        var lo = rec.firstSegment, hi = rec.firstSegment + rec.segmentCount - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if segments[mid].cum <= d { lo = mid } else { hi = mid - 1 }
        }
        let seg = segments[lo]
        let u = Swift.min(d - seg.cum, seg.len)
        let t = u / seg.len
        let off = rec.laneOffsets[lane.lane]
        // The lane line is the mitred offset: the centre point plus the offset along the mitre vector blended between the segment ends.
        let mx = seg.mitreAx + (seg.mitreBx - seg.mitreAx) * t, mz = seg.mitreAz + (seg.mitreBz - seg.mitreAz) * t
        return Pose(position: Vec3(seg.ax + seg.dx * u + mx * off, seg.ay + (seg.by - seg.ay) * t, seg.az + seg.dz * u + mz * off),
                    yaw: seg.yaw)
    }

    public func routePosition(of position: Vec3) -> RoutePosition? {
        // Where the point is on the road decides the flags; the route carriageway gives distance and yaw.
        let here = nearest(position.x, position.y, position.z, maxDistance: Self.onRoadSearchMetres, routeOnly: false)
        var onRoute = false, onSide = false
        if let here {
            switch records[Int(segments[here.seg].road)].role {
            case .route: onRoute = true
            case .sideRoad: onSide = true
            default: break
            }
        }
        var route = here.flatMap { segments[$0.seg].isRoute ? $0 : nil }
        if route == nil {
            route = nearest(position.x, position.y, position.z, maxDistance: Self.onRoadSearchMetres, routeOnly: true)
                ?? nearest(position.x, position.y, position.z, maxDistance: Self.routeSearchMetres, routeOnly: true)
        }
        guard let r = route else { return nil }
        let seg = segments[r.seg]
        guard let base = records[Int(seg.road)].routeOffset else { return nil }
        return RoutePosition(distanceAlongMetres: base + seg.cum + r.u, lateralMetres: r.s, onRouteCarriageway: onRoute,
                             onSideRoad: onSide, routeYaw: seg.yaw)
    }

    /// A point within this many metres of a road surface counts as on that road.
    static var onRoadSearchMetres: Double { 30 }
    /// `routePosition` gives up beyond this distance from the route carriageway.
    static var routeSearchMetres: Double { 300 }
}
