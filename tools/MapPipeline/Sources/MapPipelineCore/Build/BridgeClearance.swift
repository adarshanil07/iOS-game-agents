// Owner: map-data task (gameplay-engineer, T-051). A side road that bridges over a carriageway but is too short to
// climb a full clearance (8% ramp) ends up with a deck 0.3 to 5 m above the road it crosses: the car drives through
// it. Such side roads are already closed to the player, so the simplest fix that looks right is to cut the side road
// back before the first such crossing, flatten the stub to its start height and close it with its own block prop.
// Deterministic; runs at the end of the build and as `map-pipeline fix-bridges` on the shipped file.
import CoreContracts
import Foundation

public enum BridgeClearance {
    /// Surfaces crossing with a height gap in this range are neither a level crossing nor a real bridge.
    public static let gapRange = 0.3...5.0
    /// Plan distance kept between the closure and the edge of the carriageway it stops short of.
    static let setbackMetres = 1.0
    /// A cut side road keeps at least this much road so the closure has something to sit on.
    static let minStubMetres = 2.0

    public struct Crossing: Sendable, Equatable {
        public var road: RoadID, other: RoadID
        public var gapMetres: Double
        public var x: Double, z: Double
    }

    /// Every pair of roads whose centre lines cross in plan with a height gap inside `gapRange`.
    public static func crossings(in route: RouteSectionData) throws -> [Crossing] {
        try HeightSmoother.validate(route)
        var out: [Crossing] = []
        let roads = route.roads
        for i in roads.indices {
            for j in (i + 1)..<max(roads.count, i + 1) {
                let (a, b) = (roads[i].centreline, roads[j].centreline)
                for p in 1..<max(a.count, 1) {
                    for q in 1..<max(b.count, 1) {
                        guard let (t, u) = intersect(a[p - 1], a[p], b[q - 1], b[q]) else { continue }
                        let ya = a[p - 1].y + t * (a[p].y - a[p - 1].y), yb = b[q - 1].y + u * (b[q].y - b[q - 1].y)
                        let gap = abs(ya - yb)
                        if gapRange.contains(gap) {
                            out.append(Crossing(road: roads[i].id, other: roads[j].id, gapMetres: gap,
                                                x: a[p - 1].x + t * (a[p].x - a[p - 1].x), z: a[p - 1].z + t * (a[p].z - a[p - 1].z)))
                        }
                    }
                }
            }
        }
        return out
    }

    /// Cuts every side road that crosses another road inside the gap range. Idempotent.
    public static func apply(_ route: RouteSectionData) throws -> RouteSectionData {
        var out = route
        let found = try crossings(in: route)
        for ri in route.roads.indices where route.roads[ri].role == .sideRoad {
            let road = route.roads[ri]
            let others = Set(found.filter { $0.road == road.id || $0.other == road.id }.map { $0.road == road.id ? $0.other : $0.road })
            guard !others.isEmpty else { continue }
            let line = Polyline(road.centreline)
            // First point (0.25 m steps) that comes within a carriageway edge plus setback of a crossed road.
            var cut = line.total
            let probes = route.roads.filter { others.contains($0.id) }.map { ($0, Polyline($0.centreline), $0.lanes.reduce(0) { $0 + $1.widthMetres } / 2 + setbackMetres) }
            var s = 0.0
            search: while s <= line.total {
                let p = Plan.xz(line.sample(s).pos)
                for (_, other, reach) in probes where other.project(p).offset < reach { cut = s; break search }
                s += 0.25
            }
            cut = min(max(cut - 0.5, minStubMetres), line.total)
            guard cut < line.total - 1e-6 else { continue }
            var pts = line.slice(from: 0, to: cut)
            let y0 = road.centreline[0].y
            pts = pts.map { Vec3($0.x, y0, $0.z) }
            out.roads[ri].centreline = pts.map { Vec3(q2($0.x), q2($0.y), q2($0.z)) }
            let newLength = Polyline(out.roads[ri].centreline).total
            out.roads[ri].drivableLengthMetres = q2(newLength)
            moveBlock(&out, road: road, kind: road.blockKind, oldEnd: line.sample(road.drivableLengthMetres ?? line.total).pos, newEnd: Polyline(out.roads[ri].centreline))
            out.roads[ri].speedLimits = trimmed(road.speedLimits, to: newLength)
        }
        return out
    }

    private static func q2(_ v: Double) -> Double { (v * 100).rounded() / 100 }

    /// Limit spans cover the full length, in order: shorten to the new length.
    private static func trimmed(_ spans: [LimitSpan], to length: Double) -> [LimitSpan] {
        var out: [LimitSpan] = []
        for var s in spans {
            guard s.fromMetres < length else { break }
            if s.toMetres > length { s.toMetres = q2(length) }
            out.append(s)
        }
        return out
    }

    private static func moveBlock(_ route: inout RouteSectionData, road: RoadData, kind: String?, oldEnd: Vec3, newEnd line: Polyline) {
        guard let kind else { return }
        let name = "block.\(kind)"
        let candidates = route.props.indices.filter { route.props[$0].kind == name }
        guard let k = candidates.min(by: { d2(route.props[$0].pose.position, oldEnd) < d2(route.props[$1].pose.position, oldEnd) }),
              d2(route.props[k].pose.position, oldEnd) < 1 else { return }
        let at = line.sample(line.total)
        route.props[k].pose = Pose(position: Vec3(q2(at.pos.x), q2(at.pos.y), q2(at.pos.z)), yaw: q2(yaw(from: at.dir)))
        route.props.sort { ($0.kind, $0.pose.position.x, $0.pose.position.z) < ($1.kind, $1.pose.position.x, $1.pose.position.z) }
    }

    private static func d2(_ a: Vec3, _ b: Vec3) -> Double { ((a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z)).squareRoot() }

    private static func intersect(_ a: Vec3, _ b: Vec3, _ c: Vec3, _ e: Vec3) -> (Double, Double)? {
        let rx = b.x - a.x, rz = b.z - a.z, sx = e.x - c.x, sz = e.z - c.z
        let den = rx * sz - rz * sx
        guard abs(den) > 1e-9 else { return nil }
        let qx = c.x - a.x, qz = c.z - a.z
        let t = (qx * sz - qz * sx) / den, u = (qx * rz - qz * rx) / den
        return (0...1).contains(t) && (0...1).contains(u) ? (t, u) : nil
    }
}
