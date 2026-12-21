// Owner: gameplay-engineer (T-023). GDD 3.2 kerbs and GDD 4.2 side-road blocks: where the car may not go.
import CoreContracts

/// The drivable area ends at the kerb and at a side road's block (`RoadQuerying.locate` honours both), so
/// "off the road" is the only barrier test the simulation needs.
enum RoadEdges {
    /// How far outside the road surface a point may sit and still count as on it. Road pieces are rectangles
    /// along a polyline, so a bend leaves a thin wedge uncovered on its outer side; this slack bridges it
    /// (without it a car is stopped by an invisible wall in the middle of a bend on r1s1).
    static let toleranceMetres = 0.5

    /// First of the car's leading corners and side mid-points that is off the drivable road, if any.
    /// The trailing end is skipped: it was the leading end a moment ago, and at the route start the road
    /// begins under the car's nose.
    static func offRoadPoint(_ car: VehicleState, road: any RoadQuerying) -> Vec3? {
        let forward = DMath.forward(yaw: car.pose.yaw)
        let right = DMath.right(yaw: car.pose.yaw)
        let lead = (car.speedMps < 0 ? -1.0 : 1.0) * car.size.x / 2
        let side = car.size.y / 2
        let c = car.pose.position
        func off(_ along: Double, _ across: Double) -> Vec3? {
            let p = Vec3(c.x + forward.x * along + right.x * across, c.y, c.z + forward.y * along + right.y * across)
            return road.locate(p, maxDistance: toleranceMetres) == nil ? p : nil
        }
        return off(lead, side) ?? off(lead, -side) ?? off(0, side) ?? off(0, -side)
    }

    /// How far the car's probe points (leading corners and side mid-points) sit outside the drivable road, summed, in
    /// 0.5 m steps (0 when clear). Used to accept a move out of an overlap only when it does not get deeper (T-118).
    static func overlapDepth(_ car: VehicleState, road: any RoadQuerying) -> Double {
        guard offRoadPoint(car, road: road) != nil else { return 0 }
        let forward = DMath.forward(yaw: car.pose.yaw)
        let right = DMath.right(yaw: car.pose.yaw)
        let lead = (car.speedMps < 0 ? -1.0 : 1.0) * car.size.x / 2
        let side = car.size.y / 2
        let c = car.pose.position
        var total = 0.0
        for (along, across) in [(lead, side), (lead, -side), (0.0, side), (0.0, -side)] {
            let p = Vec3(c.x + forward.x * along + right.x * across, c.y, c.z + forward.y * along + right.y * across)
            var reach = toleranceMetres
            while reach < 8, road.locate(p, maxDistance: reach) == nil { reach += 0.5 }
            total += reach - toleranceMetres
        }
        return total
    }

    /// Normal of an angled lane-drop kerb at `point`, only if the car is moving into it (D-A19). Near the joint
    /// with the wider road the generic rule can pick that road's end and give a head-on normal; this one cannot.
    static func taperNormal(at point: Vec3, car: VehicleState, road: any RoadQuerying) -> Vec2? {
        guard let n = road.taperNormal(near: point, maxDistance: 1) else { return nil }
        let v = DMath.forward(yaw: car.pose.yaw) * car.speedMps
        return dot(v, n) > 0 ? n : nil
    }

    /// Unit vector in plan view pointing from the road surface towards `point`: the barrier's outward normal.
    /// Falls back to the car's own heading (a head-on hit) when the road cannot be found.
    static func outwardNormal(at point: Vec3, car: VehicleState, road: any RoadQuerying) -> Vec2 {
        if let n = taperNormal(at: point, car: car, road: road) { return n }
        let reach = car.size.x + car.size.y
        if let loc = road.locate(point, maxDistance: reach), let q = road.pose(on: loc.lane, atDistance: loc.distance) {
            // Which way is the point outside: past the end of the road piece, or beyond the outer lane edge?
            let t = DMath.forward(yaw: q.yaw), r = DMath.right(yaw: q.yaw)
            let d = Plan.xz(point) - Plan.xz(q.position)
            let along = dot(d, t), across = dot(d, r)
            let lanes = road.lanes(of: loc.lane.road)
            let halfLane = loc.lane.lane < lanes.count ? lanes[loc.lane.lane].widthMetres / 2 : 0
            let lateralOver = max(0, abs(across) - halfLane)
            if max(abs(along), lateralOver) > 1e-6 {
                if abs(along) > lateralOver { return along >= 0 ? t : -t }
                return across >= 0 ? r : -r
            }
        }
        let forward = DMath.forward(yaw: car.pose.yaw)
        return car.speedMps < 0 ? -forward : forward
    }

    /// Height of the road surface under `position`, if the road is found (keeps the car on flyovers and ramps).
    static func surfaceHeight(at position: Vec3, size: Vec3, road: any RoadQuerying) -> Double? {
        guard let loc = road.locate(position, maxDistance: size.x + size.y),
              let pose = road.pose(on: loc.lane, atDistance: loc.distance) else { return nil }
        return pose.position.y
    }
}
