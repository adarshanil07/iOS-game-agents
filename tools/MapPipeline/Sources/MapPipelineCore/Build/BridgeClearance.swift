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

    /// Cuts every side road that crosses another road inside the gap range. Idempotent. Fails closed: throws when a
    /// crossing is left, a cut road has no block kind or no block near its old end, a kept stub still reaches the
    /// crossed carriageway, or the moved block would sit on a route, opposing or junction road. A road that cannot be
    /// closed clear of the ring (its stub is too short to hold the block) is dropped with its links and block.
    public static func apply(_ route: RouteSectionData) throws -> RouteSectionData {
        var out = route
        let found = try crossings(in: route)
        let ids = route.roads.filter { $0.role == .sideRoad }.map(\.id)
        for id in ids {
            guard let road = route.roads.first(where: { $0.id == id }) else { continue }
            let others = Set(found.filter { $0.road == id || $0.other == id }.map { $0.road == id ? $0.other : $0.road })
            guard !others.isEmpty else { continue }
            let line = Polyline(road.centreline)
            // First point (0.25 m steps) that comes within a carriageway edge plus setback of a crossed road.
            var cut = line.total
            let crossed = route.roads.filter { others.contains($0.id) }
            let probes = crossed.map { (Polyline($0.centreline), halfWidth($0) + setbackMetres) }
            var s = 0.0
            search: while s <= line.total {
                let p = Plan.xz(line.sample(s).pos)
                for (other, reach) in probes where other.project(p).offset < reach { cut = s; break search }
                s += 0.25
            }
            cut = min(max(cut - 0.5, minStubMetres), line.total)
            guard cut < line.total - 1e-6 else { continue }
            guard let kind = road.blockKind else { throw PipelineError.build("bridge clearance: \(id) has no block kind to close its stub") }
            let oldEnd = line.sample(road.drivableLengthMetres ?? line.total).pos
            guard let k = blockIndex(out, kind: kind, near: oldEnd) else { throw PipelineError.build("bridge clearance: \(id) has no block near its old end") }
            // Back the end off until the block clears the route, opposing and junction roads, or drop the road.
            let y0 = road.centreline[0].y
            var stub: [Vec3] = []
            var placed: Pose?
            while true {
                stub = line.slice(from: 0, to: cut).map { Vec3(q2($0.x), q2(y0), q2($0.z)) }
                let end = Polyline(stub).sample(Polyline(stub).total)
                let pose = Pose(position: Vec3(q2(end.pos.x), q2(end.pos.y), q2(end.pos.z)), yaw: q2(yaw(from: end.dir)))
                var probe = out.props[k]
                probe.pose = pose
                if overlaps(probe, out.roads.filter { $0.role != .sideRoad }).isEmpty { placed = pose; break }
                if cut - 0.25 < minStubMetres - 1e-9 { break }
                cut -= 0.25
            }
            guard let pose = placed else {
                try drop(road: id, block: k, from: &out)
                continue
            }
            let ri = out.roads.firstIndex { $0.id == id }!
            out.roads[ri].centreline = stub
            let newLength = Polyline(stub).total
            out.roads[ri].drivableLengthMetres = q2(newLength)
            out.roads[ri].speedLimits = trimmed(road.speedLimits, to: newLength)
            out.props[k].pose = pose
            for c in crossed {
                let cl = Polyline(c.centreline)
                if stub.contains(where: { cl.project(Plan.xz($0)).offset < halfWidth(c) }) {
                    throw PipelineError.build("bridge clearance: kept stub of \(id) still reaches \(c.id)")
                }
            }
        }
        out.props.sort { ($0.kind, $0.pose.position.x, $0.pose.position.z) < ($1.kind, $1.pose.position.x, $1.pose.position.z) }
        if let left = try crossings(in: out).first {
            throw PipelineError.build("bridge clearance: crossing left between \(left.road) and \(left.other), gap \(left.gapMetres) m")
        }
        return out
    }

    static func halfWidth(_ road: RoadData) -> Double { road.lanes.reduce(0) { $0 + $1.widthMetres } / 2 }

    /// Roads whose surface (centre line distance below half the summed lane widths) the prop's rotated footprint touches.
    static func overlaps(_ prop: PropData, _ roads: [RoadData]) -> [RoadID] {
        guard prop.solid else { return [] }
        let (c, sn) = (cos(prop.pose.yaw), sin(prop.pose.yaw))
        var pts: [Vec2] = []
        let hx = prop.size.x / 2, hz = prop.size.z / 2
        let nu = max(Int((hx * 8).rounded(.up)), 1), nv = max(Int((hz * 8).rounded(.up)), 1)
        for i in 0...nu {
            for j in 0...nv {
                let u = -hx + 2 * hx * Double(i) / Double(nu), v = -hz + 2 * hz * Double(j) / Double(nv)
                pts.append(Vec2(prop.pose.position.x + u * c + v * sn, prop.pose.position.z - u * sn + v * c))
            }
        }
        return roads.filter { r in
            let line = Polyline(r.centreline)
            let hw = halfWidth(r) - 0.01
            return r.centreline.count > 1 && pts.contains { line.project($0).offset < hw }
        }.map(\.id)
    }

    private static func blockIndex(_ route: RouteSectionData, kind: String, near end: Vec3) -> Int? {
        let name = "block.\(kind)"
        let k = route.props.indices.filter { route.props[$0].kind == name }
            .min { d2(route.props[$0].pose.position, end) < d2(route.props[$1].pose.position, end) }
        return k.flatMap { d2(route.props[$0].pose.position, end) < 1 ? $0 : nil }
    }

    /// Removes a side road, its block prop, its junction links (and junctions left with none). Throws if anything
    /// else still names the road.
    private static func drop(road id: RoadID, block k: Int, from route: inout RouteSectionData) throws {
        route.props.remove(at: k)
        route.roads.removeAll { $0.id == id }
        for j in route.junctions.indices { route.junctions[j].links.removeAll { $0.from.road == id || $0.to.road == id } }
        route.junctions.removeAll { $0.links.isEmpty }
        let text = String(decoding: try JSONEncoder().encode(route), as: UTF8.self)
        if text.contains("\"\(id.rawValue)\"") { throw PipelineError.build("bridge clearance: \(id) is still referenced after dropping it") }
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
