// Owner: map-data task (gameplay-engineer). T-097: map pipeline v2. Scenery roads for the visible band, then the
// format 2 data on the finished route: pairing and edge profiles, junction surfaces, structures, terrain, markings.
import CoreContracts
import Foundation

extension RouteBuilder {
    static let viewRadiusMetres = 400.0       // scenery roads are kept this near a drivable road
    static let minSceneryMetres = 12.0

    /// Every other drivable way in the visible band as a `scenery` road. A run of a way ends on its first node past the
    /// view radius (or at the way's own end or the data edge), never mid-segment, so nothing ends in a cut slab; it joins
    /// roads already built at shared nodes. Two-way streets are one ribbon with all their lanes.
    static func sceneryRoads(model: RoadModel, excludedWays: Set<Int64>, coveredNodes: Set<Int64>, grid: PointGrid,
                             tuning: BuildTuning) -> [BuiltRoad] {
        var out: [BuiltRoad] = []
        for id in model.sortedIDs where !excludedWays.contains(id) {
            guard let w = model.ways[id], w.nodes.count >= 2 else { continue }
            let near = w.xz.map { grid.nearest(to: $0, within: viewRadiusMetres) != nil }
            var wanted = [Bool](repeating: false, count: w.nodes.count - 1)
            for i in wanted.indices {
                wanted[i] = (near[i] || near[i + 1]) && !(coveredNodes.contains(w.nodes[i]) && coveredNodes.contains(w.nodes[i + 1]))
            }
            var i = 0
            while i < wanted.count {
                guard wanted[i] else { i += 1; continue }
                var j = i
                while j + 1 < wanted.count, wanted[j + 1] { j += 1 }
                let pts = (i...(j + 1)).map { model.point(id, $0) }
                i = j + 1
                var road = makeRoad(id: "sc\(id)_\(i)", role: .scenery, way: w, points: pts, drivable: nil, block: nil, tuning: tuning)
                guard road.line.total >= minSceneryMetres else { continue }
                if !w.oneway {
                    let total = max(1, Int(w.tags["lanes"] ?? "") ?? 2)
                    road.data.lanes = (0..<total).map { k in
                        LaneData(kind: .general, widthMetres: q(tuning.defaultLaneWidth), busHours: nil, rightLine: k == total - 1 ? "solid" : "dashed")
                    }
                }
                out.append(road)
            }
        }
        return out
    }

    /// Scenery has no block to close it, so a scenery road that crosses another road 0.3 to 5 m above or below it is cut at the
    /// crossing (the longer part is kept) or dropped when too little is left.
    static func clearSceneryCrossings(_ base: RouteSectionData, roads: [RoadData], report: inout Report) throws -> [RoadData] {
        var roads = roads
        var cuts = 0
        for _ in 0..<10 {
            var probe = base
            probe.roads = roads
            let found = try BridgeClearance.crossings(in: probe)
            var handled: Set<RoadID> = []
            for c in found {
                guard let id = [c.road, c.other].first(where: { id in roads.first { $0.id == id }?.role == .scenery && !handled.contains(id) }),
                      let k = roads.firstIndex(where: { $0.id == id }) else { continue }
                handled.insert(id)
                let line = Polyline(roads[k].centreline)
                let at = line.project(Vec2(c.x, c.z)).along
                let before = at - 3, after = line.total - at - 3
                let (from, to) = before >= after ? (0.0, before) : (at + 3, line.total)
                if max(before, after) < minSceneryMetres { roads.remove(at: k); cuts += 1; continue }
                let kept = line.slice(from: from, to: to).map(q)
                roads[k].centreline = kept
                roads[k].speedLimits = [LimitSpan(fromMetres: 0, toMetres: q(Polyline(kept).total), mph: roads[k].speedLimits.first?.mph ?? 30, verified: false)]
                cuts += 1
            }
            if handled.isEmpty { break }
        }
        let left = { () -> Int in var p = base; p.roads = roads; return (try? BridgeClearance.crossings(in: p).count) ?? -1 }()
        guard left == 0 else { throw PipelineError.build("scenery roads still cross other roads at a bridge gap (\(left) crossings)") }
        report.notes.append("scenery roads cut or dropped at bridge crossings: \(cuts)")
        return roads
    }

    /// A solid block must not sit on a scenery road: cut the scenery road short of the block (longer part kept).
    static func clearSceneryProps(_ props: [PropData], roads: [RoadData], report: inout Report) throws -> [RoadData] {
        var roads = roads
        var cuts = 0
        for _ in 0..<4 {
            var changed = false
            for p in props where p.solid {
                let scenery = roads.filter { $0.role == .scenery }
                for id in BridgeClearance.overlaps(p, scenery) {
                    guard let k = roads.firstIndex(where: { $0.id == id }) else { continue }
                    let line = Polyline(roads[k].centreline)
                    let at = line.project(Plan.xz(p.pose.position)).along
                    let margin = max(p.size.x, p.size.z) + 4
                    let before = at - margin, after = line.total - at - margin
                    if max(before, after) < minSceneryMetres { roads.remove(at: k); cuts += 1; changed = true; continue }
                    let kept = (before >= after ? line.slice(from: 0, to: before) : line.slice(from: at + margin, to: line.total)).map(q)
                    roads[k].centreline = kept
                    roads[k].speedLimits = [LimitSpan(fromMetres: 0, toMetres: q(Polyline(kept).total), mph: roads[k].speedLimits.first?.mph ?? 30, verified: false)]
                    cuts += 1; changed = true
                }
            }
            if !changed { break }
        }
        let left = props.filter { $0.solid }.reduce(0) { $0 + BridgeClearance.overlaps($1, roads.filter { $0.role == .scenery }).count }
        guard left == 0 else { throw PipelineError.build("\(left) solid props still sit on scenery roads") }
        report.notes.append("scenery roads cut or dropped at solid blocks: \(cuts)")
        return roads
    }

    static func applyV2(_ base: RouteSectionData, scenery: [BuiltRoad], allRoads: [BuiltRoad],
                        sideRoads: [(road: BuiltRoad, chain: SideRoadChain)], model: RoadModel, report: inout Report) throws -> RouteSectionData {
        var route = base
        var roads = base.roads + scenery.map(\.data)
        roads = try clearSceneryCrossings(base, roads: roads, report: &report)
        roads = try clearSceneryProps(base.props, roads: roads, report: &report)
        // Pairing and the central reservation.
        var barriers: [BarrierData] = []
        let pairing = RoadEdges.pair(&roads, barriers: &barriers)
        report.notes.append("carriageways paired: \(pairing.partner.count) roads, \(barriers.count) reservation barrier spans")
        // Junction surfaces.
        var notes: [String] = []
        let surfaces = JunctionSurfaces.build(roads: roads, notes: &notes)
        report.notes.append(contentsOf: notes)
        for (i, s) in surfaces.enumerated() {
            route.junctions.append(JunctionData(id: JunctionID(String(format: "js%02d", i + 1)), kind: s.kind, position: s.centre, links: [], signal: nil, surface: s.surface))
        }
        report.notes.append("junction surfaces: \(surfaces.count) (\(surfaces.filter { $0.kind == .roundabout }.count) roundabouts)")
        // Markings.
        var markings = MarkingsV2.chevrons(roads: roads) + MarkingsV2.laneDropArrows(roads: roads, routeOrder: base.routePath.roads)
        for (road, chain) in sideRoads where road.data.roadClass != .slip {
            guard let seed = model.nodePos[chain.seedNode],
                  let owner = allRoads.first(where: { $0.data.role != .sideRoad && $0.line.project(seed).offset < 1.0 }) else { continue }
            let oneway = model.ways[chain.firstWay]?.oneway ?? false
            guard !oneway || chain.id.hasSuffix("_b") else { continue }
            if let m = MarkingsV2.giveWayLine(side: road, ownerHalfWidth: owner.halfWidth + 0.5) { markings.append(m) }
        }
        route.markings = markings
        // Structures, terrain, bounds.
        route.structures = Structures.build(roads: roads)
        route.barriers = barriers
        var lo = route.bounds.min, hi = route.bounds.max
        for r in scenery { for p in r.data.centreline { lo = Vec2(min(lo.x, p.x), min(lo.y, p.z)); hi = Vec2(max(hi.x, p.x), max(hi.y, p.z)) } }
        route.bounds = Bounds2(min: q(lo), max: q(hi))
        route.roads = roads
        route.terrain = Structures.terrain(roads: roads, bounds: route.bounds)
        route.formatVersion = RouteSectionData.currentFormatVersion
        return route
    }
}
