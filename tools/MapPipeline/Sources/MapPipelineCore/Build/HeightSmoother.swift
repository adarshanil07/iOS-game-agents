// Owner: map-data task (gameplay-engineer). Makes linked road ends meet in height on an existing route file, for
// when the raw OSM cache is not available. Deterministic; only centreline heights change, and only downwards.
import CoreContracts
import Foundation

public enum HeightSmoother {
    /// Ends whose plan positions are this close are one joint.
    public static let jointMetres = 0.05
    /// Ramp limit while propagating. `Defaults.maxGrade` (0.08) plus slack for the 1 cm rounding of the shipped file,
    /// so untouched ramps are not nudged.
    static let gradeLimit = 0.085

    public struct Step: Sendable, Equatable {
        public var from: RoadID, to: RoadID, metres: Double
    }

    struct EndRef: Hashable { var road: Int; var atStart: Bool }

    /// Joints: junction links (previous road end to next road start) and road ends that coincide in plan.
    static func joints(_ route: RouteSectionData) -> [[EndRef]] {
        let index = Dictionary(uniqueKeysWithValues: route.roads.enumerated().map { ($1.id, $0) })
        var ends: [EndRef] = []
        for (i, r) in route.roads.enumerated() where r.centreline.count >= 2 { ends += [EndRef(road: i, atStart: true), EndRef(road: i, atStart: false)] }
        var parent = Dictionary(uniqueKeysWithValues: ends.map { ($0, $0) })
        func find(_ x: EndRef) -> EndRef { var r = x; while parent[r]! != r { r = parent[r]! }; return r }
        func union(_ a: EndRef, _ b: EndRef) { let (x, y) = (find(a), find(b)); if x != y { parent[y] = x } }
        func point(_ e: EndRef) -> Vec3 { let c = route.roads[e.road].centreline; return e.atStart ? c[0] : c[c.count - 1] }
        for j in route.junctions {
            for l in j.links {
                guard let a = index[l.from.road], let b = index[l.to.road] else { continue }
                let (ea, eb) = (EndRef(road: a, atStart: false), EndRef(road: b, atStart: true))
                if parent[ea] != nil, parent[eb] != nil { union(ea, eb) }
            }
        }
        for i in ends.indices {
            for k in (i + 1)..<max(ends.count, i + 1) where ends[i].road != ends[k].road {
                let (p, q) = (point(ends[i]), point(ends[k]))
                if ((p.x - q.x) * (p.x - q.x) + (p.z - q.z) * (p.z - q.z)).squareRoot() <= jointMetres { union(ends[i], ends[k]) }
            }
        }
        var groups: [EndRef: [EndRef]] = [:]
        for e in ends { groups[find(e), default: []].append(e) }
        return groups.values.filter { $0.count > 1 }
            .map { $0.sorted { ($0.road, $0.atStart ? 0 : 1) < ($1.road, $1.atStart ? 0 : 1) } }
            .sorted { ($0[0].road, $0[0].atStart ? 0 : 1) < ($1[0].road, $1[0].atStart ? 0 : 1) }
    }

    /// Rejects what the smoother cannot work on: two roads with one id (links would be ambiguous) and heights that
    /// are not finite (a NaN never equals its target, so the levelling loop would not end).
    public static func validate(_ route: RouteSectionData) throws {
        var seen: Set<RoadID> = []
        for r in route.roads {
            guard seen.insert(r.id).inserted else { throw PipelineError.build("duplicate road id \(r.id)") }
            for p in r.centreline where !(p.x.isFinite && p.y.isFinite && p.z.isFinite) {
                throw PipelineError.build("road \(r.id) has a non-finite centreline value")
            }
        }
    }

    /// Height differences larger than `tolerance` between ends of one joint.
    public static func steps(in route: RouteSectionData, tolerance: Double = 0.05) throws -> [Step] {
        try validate(route)
        var out: [Step] = []
        for g in joints(route) {
            let hs = g.map { e -> Double in let c = route.roads[e.road].centreline; return e.atStart ? c[0].y : c[c.count - 1].y }
            if let lo = hs.min(), let hi = hs.max(), hi - lo > tolerance {
                out.append(Step(from: route.roads[g[0].road].id, to: route.roads[g[g.count - 1].road].id, metres: hi - lo))
            }
        }
        return out
    }

    /// Lowers heights (by magnitude) until every joint is level and no segment is steeper than the ramp limit.
    public static func smooth(_ route: RouteSectionData) throws -> RouteSectionData {
        try validate(route)
        var out = route
        let groups = joints(route)
        var changed = true
        func get(_ e: EndRef) -> Double { let c = out.roads[e.road].centreline; return c[e.atStart ? 0 : c.count - 1].y }
        func set(_ e: EndRef, _ y: Double) { let i = e.atStart ? 0 : out.roads[e.road].centreline.count - 1; out.roads[e.road].centreline[i].y = y }
        while changed {
            changed = false
            for g in groups {
                // The lowest magnitude wins; a sunken end keeps its sign.
                let target = g.map(get).min { abs($0) < abs($1) } ?? 0
                for e in g where get(e) != target { set(e, target); changed = true }
            }
            for ri in out.roads.indices {
                var c = out.roads[ri].centreline
                guard c.count >= 2 else { continue }
                func pass(_ i: Int, _ j: Int) {
                    let d = ((c[i].x - c[j].x) * (c[i].x - c[j].x) + (c[i].z - c[j].z) * (c[i].z - c[j].z)).squareRoot()
                    let cap = abs(c[j].y) + gradeLimit * d
                    if abs(c[i].y) > cap + 1e-9 { c[i].y = (c[i].y < 0 ? -1 : 1) * (cap * 100).rounded(.down) / 100; changed = true }
                }
                for i in 1..<c.count { pass(i, i - 1) }
                for i in stride(from: c.count - 2, through: 0, by: -1) { pass(i, i + 1) }
                out.roads[ri].centreline = c
            }
        }
        return out
    }
}
