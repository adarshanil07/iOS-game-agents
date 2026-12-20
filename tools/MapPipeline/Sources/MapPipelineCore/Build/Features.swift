// Owner: map-data task (gameplay-engineer). Signals, junction links, cameras and cover zones.
import CoreContracts
import Foundation

struct BuiltSignal { var node: Int64; var data: SignalData }

extension RouteBuilder {
    static func signalData(model: RoadModel, osm: OSMData, projection: LocalProjection, routeRoads: [BuiltRoad], tuning: BuildTuning) -> [BuiltSignal] {
        var out: [BuiltSignal] = []
        for n in osm.nodes where n.rawTags["highway"] == "traffic_signals" {
            let p = Plan.xz(projection.project(GeoPoint(lat: n.lat, lon: n.lon)))
            var best: (road: BuiltRoad, along: Double, off: Double)?
            for r in routeRoads {
                let pr = r.line.project(p)
                if pr.offset <= Defaults.signalMatchMetres, pr.offset < (best?.off ?? .infinity) { best = (r, pr.along, pr.offset) }
            }
            guard let b = best else { continue }
            let extent = b.road.lineExtent(at: b.along, margin: 0.5)
            let line = crossLine(b.road.line.sample(b.along), left: extent.left, right: extent.right)
            out.append(BuiltSignal(node: n.id, data: SignalData(
                id: SignalID("sg\(n.id)"), stopLines: [.init(road: b.road.data.id, distance: q(b.along), line: line)],
                cycleSeconds: tuning.signalCycle, greenSeconds: tuning.signalGreen, source: [SourceRef(kind: .osmNode, id: String(n.id))])))
        }
        return out
    }

    static func junctionData(model: RoadModel, owners: [BuiltRoad], routeRoads: [BuiltRoad],
                             sideRoads: [(road: BuiltRoad, chain: SideRoadChain)], signalAt: [Int64: SignalID]) -> [JunctionData] {
        var out: [JunctionData] = []
        // Where one route road hands over to the next.
        for i in 0..<max(routeRoads.count - 1, 0) {
            let a = routeRoads[i], b = routeRoads[i + 1]
            let na = a.data.lanes.count, nb = b.data.lanes.count
            let links = JointLinks.links(from: a.data, to: b.data)
            let signal = signalAt[a.endNode]
            let kind: JunctionData.Kind = signal != nil ? .signalised : nb > na ? .merge : nb < na ? .diverge : .priority
            out.append(JunctionData(id: JunctionID(String(format: "jn%02d", i + 1)), kind: kind, position: a.line.pts[a.line.pts.count - 1],
                                    links: links, signal: signal))
        }
        // Where one piece of the opposing carriageway hands over to the next, so traffic on it carries on (T-063).
        let opposing = owners.filter { $0.data.role == .opposing }.map(\.data)
        for a in opposing.sorted(by: { $0.id < $1.id }) {
            guard let b = JointLinks.next(after: a, in: opposing), let end = a.centreline.last else { continue }
            let na = a.lanes.count, nb = b.lanes.count
            out.append(JunctionData(id: JunctionID("jo_\(a.id.rawValue)"), kind: nb > na ? .merge : nb < na ? .diverge : .priority,
                                    position: end, links: JointLinks.links(from: a, to: b), signal: nil))
        }
        // Where side roads and slips leave.
        var byNode: [Int64: JunctionData] = [:]
        for (road, chain) in sideRoads.sorted(by: { $0.chain.id < $1.chain.id }) {
            guard let seedPos = model.nodePos[chain.seedNode] else { continue }
            guard let owner = owners.first(where: { $0.line.project(seedPos).offset < 1.0 }) else { continue }
            let at = owner.line.project(seedPos).pos
            let link = LaneLink(from: LaneRef(road: owner.data.id, lane: 0), to: LaneRef(road: road.data.id, lane: 0))
            if var j = byNode[chain.seedNode] {
                j.links.append(link); byNode[chain.seedNode] = j
            } else {
                let signal = signalAt[chain.seedNode]
                let kind: JunctionData.Kind = signal != nil ? .signalised : owner.data.role == .junction ? .roundabout
                    : (model.ways[chain.firstWay]?.oneway ?? false) ? (chain.id.hasSuffix("_f") ? .diverge : .merge) : .priority
                byNode[chain.seedNode] = JunctionData(id: JunctionID("j\(chain.seedNode)"), kind: kind, position: q(at), links: [link], signal: signal)
            }
        }
        out.append(contentsOf: byNode.keys.sorted().compactMap { byNode[$0] })
        return out.sorted { $0.id < $1.id }
    }

    /// Fixed-speed cameras from the level file, each on its own OSM way. A camera that does not enforce the player
    /// (`enforcesPlayerRoute: false`) goes on its own carriageway (an opposing road) and must never land on a route road.
    static func cameraData(level: LevelSection, projection: LocalProjection, routeRoads: [BuiltRoad], opposing: [BuiltRoad] = []) throws -> [CameraData] {
        var out: [CameraData] = []
        for c in level.cameras where c.scope == "slice" && c.type == CameraType.fixedSpeed.rawValue {
            guard let lat = c.lat, let lon = c.lon, let limit = c.limitMph else { throw PipelineError.build("camera \(c.id) has no position or limit") }
            let p = Plan.xz(projection.project(GeoPoint(lat: lat, lon: lon)))
            let enforcesPlayer = c.enforcesPlayerRoute ?? true
            var candidates = enforcesPlayer ? routeRoads : opposing
            if let way = c.osmWay {
                candidates = candidates.filter { $0.ways.contains(way) }
                if candidates.isEmpty {
                    let routeHas = routeRoads.contains { $0.ways.contains(way) }
                    throw PipelineError.build(enforcesPlayer
                        ? "camera \(c.id) sits on OSM way \(way), which the player route does not use"
                        : routeHas ? "camera \(c.id) does not enforce the player but sits on route way \(way)"
                                   : "camera \(c.id): its OSM way \(way) is not an opposing carriageway near the route")
                }
            }
            var best: (road: BuiltRoad, along: Double, off: Double)?
            for r in candidates {
                let pr = r.line.project(p)
                if pr.offset < (best?.off ?? .infinity) { best = (r, pr.along, pr.offset) }
            }
            guard let b = best, b.off <= Defaults.cameraMatchMetres else {
                throw PipelineError.build("camera \(c.id) is more than \(Int(Defaults.cameraMatchMetres)) m from its carriageway")
            }
            if !enforcesPlayer {
                // Fail closed: a non-enforcing camera must not end up on a route road, whatever the way data says.
                let onRoute = routeRoads.contains { $0.data.id == b.road.data.id }
                let nearerRoute = routeRoads.contains { $0.line.project(p).offset < b.off && c.osmWay == nil }
                guard !onRoute, !nearerRoute else { throw PipelineError.build("camera \(c.id) does not enforce the player but would land on a route road") }
            }
            let at = b.road.line.sample(b.along)
            let extent = b.road.lineExtent(at: b.along, margin: 0.5)
            let source = c.osmNode.map { SourceRef(kind: .osmNode, id: String($0)) } ?? SourceRef(kind: .levelData, id: c.id)
            out.append(CameraData(
                id: CameraID(c.id), type: .fixedSpeed, origin: c.source == "osm" ? .osm : .design, illustrative: c.illustrative,
                position: q(Vec3(p.x, at.pos.y + 5, p.y)), enforcesRoad: b.road.data.id,
                facingVerified: c.verified && (c.facing ?? "unknown") != "unknown",
                triggerLine: crossLine(at, left: extent.left, right: extent.right), triggerDistance: q(b.along),
                exitLine: nil, exitDistance: nil, limitMph: limit, anchor: nil, source: [source]))
        }
        return out.sorted { $0.id < $1.id }
    }

    /// The level's mobile-van candidate spots as `mobileVan` cameras on the player's route, in the level file's order
    /// (the order is part of ranked-run determinism). `atM` is metres from the start line. The detection range is
    /// runtime tuning (enforcement.json mobileVan.detectionRangeMetres), so it is not stored here.
    static func vanCameras(level: LevelSection, routeRoads: [BuiltRoad], offsets: [Double], startAlong: Double, routeLength: Double,
                           tuning: BuildTuning) throws -> [CameraData] {
        try (level.mobileVanCandidates ?? []).map { v in
            guard v.runtimeCameraType == CameraType.mobileVan.rawValue else { throw PipelineError.build("van candidate \(v.id) has runtime type \(v.runtimeCameraType)") }
            guard v.enforcesPlayerRoute, v.atM >= 0, v.atM <= routeLength else { throw PipelineError.build("van candidate \(v.id) is not on the player route") }
            let whole = startAlong + v.atM
            let road = roadAt(routeRoads, offsets: offsets, along: whole)
            let index = routeRoads.firstIndex { $0.data.id == road.data.id } ?? 0
            let local = min(max(whole - offsets[index], 0), road.line.total)
            let at = road.line.sample(local)
            guard v.side == "left" || v.side == "right" else { throw PipelineError.build("van candidate \(v.id) has unknown side \(v.side)") }
            let sign: Double = v.side == "left" ? -1 : 1
            let extent = road.lineExtent(at: local, margin: 0.5)
            let edges = road.data.drivableEdges(atDistance: local)
            let lateral = rightOf(at.dir) * (sign * ((sign < 0 ? -edges.left : edges.right) + tuning.vanVergeOffset))
            return CameraData(
                id: CameraID(v.id), type: .mobileVan, origin: .design, illustrative: v.illustrative,
                position: q(Vec3(at.pos.x + lateral.x, at.pos.y + Defaults.vanHeadHeightMetres, at.pos.z + lateral.y)),
                enforcesRoad: road.data.id, facingVerified: false,
                triggerLine: crossLine(at, left: extent.left, right: extent.right), triggerDistance: q(local),
                exitLine: nil, exitDistance: nil, limitMph: v.limitMph, anchor: nil, source: [SourceRef(kind: .levelData, id: v.id)])
        }
    }

    static func coverZones(model: RoadModel, near: PointGrid, tuning: BuildTuning) -> [CoverZoneData] {
        var zones: [(id: Int64, zone: CoverZoneData)] = []
        for id in model.sortedIDs {
            guard let w = model.ways[id], w.layer != 0 else { continue }
            let pts = w.nodes.indices.map { model.point(id, $0) }
            let line = Polyline(pts)
            guard line.total > 5, pts.contains(where: { near.nearest(to: Plan.xz($0), within: Defaults.coverCorridorMetres) != nil }) else { continue }
            let half = Double(RoadRules.laneCount(w)) * tuning.defaultLaneWidth / 2 + 1.5
            let raised = w.layer > 0
            // Sample the structure every 4 m; it covers a road if that road passes under it (or over it, for an
            // underpass) within the road's own half-width and at least 3 m apart in height.
            var crosses = false
            outer: for oid in model.sortedIDs where oid != id {
                guard let other = model.ways[oid] else { continue }
                let r = Polyline(other.nodes.indices.map { model.point(oid, $0) })
                let halfWidth = Double(RoadRules.laneCount(other)) * tuning.defaultLaneWidth / 2
                var s = 0.0
                while s <= line.total {
                    let sp = line.sample(s).pos
                    let pr = r.project(Plan.xz(sp))
                    if pr.offset < halfWidth + 1.5, raised ? pr.pos.y <= sp.y - 3 : pr.pos.y >= sp.y + 3 { crosses = true; break outer }
                    s += 4
                }
            }
            guard crosses else { continue }
            var left: [Vec2] = [], right: [Vec2] = []
            for i in pts.indices {
                let a = Plan.xz(pts[max(i - 1, 0)]), b = Plan.xz(pts[min(i + 1, pts.count - 1)])
                let d = b - a
                let dir = d / max(length(d), 1e-9)
                let n = rightOf(dir) * half
                right.append(Plan.xz(pts[i]) + n); left.append(Plan.xz(pts[i]) - n)
            }
            let deck = raised ? (pts.map(\.y).max() ?? 0) : 0
            zones.append((id, CoverZoneData(kind: raised ? .flyover : .underpass, outline: (left + right.reversed()).map(q),
                                            clearanceHeight: q(raised ? deck - Defaults.deckThicknessMetres : Defaults.underpassClearance),
                                            deckHeight: q(deck))))
        }
        return zones.map(\.zone)
    }
}
