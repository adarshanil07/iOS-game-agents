// Owner: gameplay-engineer. Straight run-on roads past both ends of the route so the carriageway never ends in view (T-116).
import CoreContracts
import simd

enum RouteRunOn {
    /// Equal to the camera far plane (WorldView.farMetres, 900 m): the road never ends inside the view distance.
    static let lengthMetres = 900.0

    /// The route with a straight copy of the first carriageway running back from its start and of the last running on
    /// from its end. Appended last, so every existing road keeps its index. Used by the world build only.
    static func extended(_ route: RouteSectionData) -> RouteSectionData {
        var out = route
        let roads = route.roads
        func isCarriageway(_ r: RoadData) -> Bool { r.role == .route && r.structure == .ground && !r.lanes.isEmpty && r.centreline.count >= 2 }
        func near(_ a: Vec3, _ b: Vec3) -> Bool { simd_length(Vec2(a.x - b.x, a.z - b.z)) < 0.5 }
        let head = roads.first { r in isCarriageway(r) && !roads.contains { $0.id != r.id && ($0.centreline.last).map { near($0, r.centreline[0]) } == true } }
        let tail = roads.last { r in isCarriageway(r) && !roads.contains { $0.id != r.id && ($0.centreline.first).map { near($0, r.centreline[r.centreline.count - 1]) } == true } }
        if let head, let run = runOn(of: head, atStart: true) { out.roads.append(run) }
        if let tail, let run = runOn(of: tail, atStart: false) { out.roads.append(run) }
        return out
    }

    private static func runOn(of road: RoadData, atStart: Bool) -> RoadData? {
        let c = road.centreline
        let anchor = atStart ? c[0] : c[c.count - 1]
        let other = atStart ? c[1] : c[c.count - 2]
        let d = Vec2(anchor.x - other.x, anchor.z - other.z) // direction leaving the road at that end
        let len = simd_length(d)
        guard len > 0.01 else { return nil }
        let u = d / len
        let far = Vec3(anchor.x + u.x * lengthMetres, anchor.y, anchor.z + u.y * lengthMetres)
        var run = road
        run.id = RoadID(road.id.rawValue + (atStart ? "-runon-head" : "-runon-tail"))
        run.centreline = atStart ? [far, anchor] : [anchor, far]
        run.startTaper = nil
        run.pairedRoad = nil
        run.reservationWidthMetres = nil
        run.drivableLengthMetres = nil
        run.blockKind = nil
        return run
    }
}
