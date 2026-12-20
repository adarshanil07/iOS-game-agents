// Owner: map-data task (gameplay-engineer). OSM + level data -> RouteSectionData (ARCHITECTURE §8).
import CoreContracts
import Foundation

public struct BuildInputs: Sendable {
    public var routeID: String
    /// OSM `ref` of the road the section follows (level file `osmRef`), e.g. "A406".
    public var roadRef: String
    public var level: LevelSection
    public var osm: OSMData
    public var tuning: BuildTuning
    public var banned: BannedNames
    public init(routeID: String, roadRef: String, level: LevelSection, osm: OSMData, tuning: BuildTuning, banned: BannedNames) {
        self.routeID = routeID; self.roadRef = roadRef; self.level = level; self.osm = osm; self.tuning = tuning; self.banned = banned
    }
}

/// One road as the builder tracks it: the contract struct plus its polyline.
struct BuiltRoad {
    var data: RoadData
    var line: Polyline
    var ways: [Int64]
    var startNode: Int64 = 0
    var endNode: Int64 = 0
    var halfWidth: Double { data.lanes.reduce(0) { $0 + $1.widthMetres } / 2 }

    /// Left and right distances from the centre line that a trigger line must span at `along` metres from the road
    /// start, including any start taper, plus `margin` on each side (D-A19).
    func lineExtent(at along: Double, margin: Double) -> (left: Double, right: Double) {
        let e = data.drivableEdges(atDistance: along)
        return (-e.left + margin, e.right + margin)
    }
}

public enum RouteBuilder {
    public struct Report: Sendable {
        public var startSnapMetres = 0.0
        public var finishSnapMetres = 0.0
        public var routeLengthMetres = 0.0
        public var sideRoads = 0
        public var sceneryRoads = 0
        public var droppedShops: [String] = []
        public var notes: [String] = []
    }

    public static func build(_ inputs: BuildInputs) throws -> (route: RouteSectionData, report: Report) {
        let level = inputs.level, tuning = inputs.tuning
        var report = Report()
        let projection = LocalProjection(origin: level.start.geo)
        let model = RoadModel(osm: inputs.osm, projection: projection, banned: inputs.banned)

        // 1. The carriageway the run follows.
        let startXZ = Plan.xz(projection.project(level.start.geo))
        let finishXZ = Plan.xz(projection.project(level.finish.geo))
        let ref = inputs.roadRef
        let planned = try RoutePlanner.plan(model: model, ref: ref, start: startXZ, finish: finishXZ)
        report.startSnapMetres = planned.startSnapMetres

        var routeRoads: [BuiltRoad] = []
        var groups: [(way: Int64, indices: [Int])] = []
        for e in planned.edges {
            if groups.last?.way == e.way, groups[groups.count - 1].indices.last == e.from {
                groups[groups.count - 1].indices.append(e.to)
            } else {
                groups.append((e.way, [e.from, e.to]))
            }
        }
        for (i, g) in groups.enumerated() {
            guard let w = model.ways[g.way] else { continue }
            let pts = g.indices.map { model.point(g.way, $0) }
            var road = makeRoad(id: String(format: "rt%02d", i + 1), role: .route, way: w, points: pts, drivable: nil, block: nil, tuning: tuning)
            road.startNode = w.nodes[g.indices[0]]
            road.endNode = w.nodes[g.indices[g.indices.count - 1]]
            routeRoads.append(road)
        }
        let routeWayIDs = Set(groups.map(\.way))

        // Route as one polyline: where the start and finish lines fall.
        var offsets: [Double] = []
        var acc = 0.0
        var all: [Vec3] = []
        for r in routeRoads { offsets.append(acc); acc += r.line.total; all.append(contentsOf: r.line.pts) }
        var whole = Polyline(all)
        let s0 = whole.project(startXZ), f0 = whole.project(finishXZ)
        report.finishSnapMetres = f0.offset
        // A finish clamped to the end of the polyline and still far away means the route stops short of it.
        if f0.along >= whole.total - 0.01, f0.offset > Defaults.finishClampToleranceMetres {
            throw PipelineError.build("the route ends \(Int(f0.offset)) m short of the finish point")
        }
        guard f0.along > s0.along + 100 else { throw PipelineError.build("finish is not after start along the route") }
        // The planner runs to the first node past the finish; end the last road exactly at the projected finish.
        if let last = routeRoads.last, f0.along < acc - 0.01 {
            let local = f0.along - offsets[offsets.count - 1]
            guard local > 1, let w = model.ways[last.ways[0]] else { throw PipelineError.build("the finish projects before the last route road") }
            var trimmed = makeRoad(id: last.data.id.rawValue, role: .route, way: w, points: last.line.slice(from: 0, to: local), drivable: nil, block: nil, tuning: tuning)
            trimmed.startNode = last.startNode; trimmed.endNode = last.endNode
            routeRoads[routeRoads.count - 1] = trimmed
            acc = offsets[offsets.count - 1] + trimmed.line.total
            all = routeRoads.flatMap(\.line.pts)
            whole = Polyline(all)
        }
        let routeLength = f0.along - s0.along
        report.routeLengthMetres = routeLength
        try applyStartTapers(&routeRoads, tuning: tuning)

        // 2. Opposing carriageway and junction rings near the route.
        var routeGrid = PointGrid(cell: 100)
        for r in routeRoads { routeGrid.add(line: r.line) }
        var opposing: [BuiltRoad] = [], rings: [BuiltRoad] = []
        var ringWayIDs: Set<Int64> = []
        for id in model.sortedIDs where !routeWayIDs.contains(id) {
            guard let w = model.ways[id] else { continue }
            let pts = w.nodes.indices.map { model.point(id, $0) }
            let near = pts.contains { routeGrid.nearest(to: Plan.xz($0), within: Defaults.opposingMatchMetres) != nil }
            if w.highway == "trunk", w.ref == ref, w.oneway, near {
                opposing.append(makeRoad(id: "op\(id)", role: .opposing, way: w, points: pts, drivable: nil, block: nil, tuning: tuning))
            } else if w.roundabout, pts.contains(where: { routeGrid.nearest(to: Plan.xz($0), within: 60) != nil }) {
                ringWayIDs.insert(id)
            }
        }
        // Whole junction clusters (T-092 §2): a roundabout is taken as a complete ring, not only the ways near the route.
        var grew = true
        while grew {
            grew = false
            for id in model.sortedIDs where !ringWayIDs.contains(id) && !routeWayIDs.contains(id) {
                guard let w = model.ways[id], w.roundabout else { continue }
                if w.nodes.contains(where: { n in (model.nodeWays[n] ?? []).contains { ringWayIDs.contains($0) } }) { ringWayIDs.insert(id); grew = true }
            }
        }
        for id in model.sortedIDs where ringWayIDs.contains(id) {
            guard let w = model.ways[id] else { continue }
            rings.append(makeRoad(id: "jr\(id)", role: .junction, way: w, points: w.nodes.indices.map { model.point(id, $0) }, drivable: nil, block: nil, tuning: tuning))
        }

        // 3. Side roads and slips from every node of the route, opposing carriageway and rings.
        var seedSet: Set<Int64> = []
        var excluded = routeWayIDs
        for r in routeRoads + opposing + rings { for wid in r.ways { excluded.insert(wid) } }
        for wid in excluded { for n in model.ways[wid]?.nodes ?? [] where model.degree(n) >= 2 { seedSet.insert(n) } }
        let chains = SideRoads.build(model: model, seeds: Array(seedSet), excluded: excluded, tuning: tuning)
        var sideRoads: [BuiltRoad] = []
        var sidePairs: [(road: BuiltRoad, chain: SideRoadChain)] = []
        var props: [PropData] = []
        for c in chains {
            guard let w = model.ways[c.firstWay] else { continue }
            let kind = tuning.blockKinds[Int(c.firstWay % Int64(tuning.blockKinds.count))]
            var road = makeRoad(id: c.id, role: .sideRoad, way: w, points: c.points, drivable: q(c.drivable), block: kind, tuning: tuning)
            road.ways = c.wayIDs
            sideRoads.append(road)
            sidePairs.append((road, c))
            let at = road.line.sample(c.drivable)
            let width = road.halfWidth * 2 + 1
            props.append(PropData(kind: "block.\(kind)", pose: Pose(position: q(at.pos), yaw: q(yaw(from: at.dir))), solid: true, size: q(Vec3(width, 1.2, 1.0))))
        }
        report.sideRoads = sideRoads.count

        // 3b. Scenery: every other drivable way in the visible band (never drivable, T-097).
        var coveredNodes: Set<Int64> = []
        var builtWays = routeWayIDs
        for r in opposing + rings { for wid in r.ways { builtWays.insert(wid) } }
        for wid in builtWays { for n in model.ways[wid]?.nodes ?? [] { coveredNodes.insert(n) } }
        for c in chains { for n in c.nodes { coveredNodes.insert(n) } }
        var viewGrid = PointGrid(cell: 100)
        for r in routeRoads + opposing + rings + sideRoads { viewGrid.add(line: r.line) }
        let scenery = sceneryRoads(model: model, excludedWays: builtWays, coveredNodes: coveredNodes, grid: viewGrid, tuning: tuning)
        report.sceneryRoads = scenery.count

        // 4. Junction links.
        let allRoads = routeRoads + opposing + rings + sideRoads
        let ownerOrder = routeRoads + opposing + rings
        var signals = signalData(model: model, osm: inputs.osm, projection: projection, routeRoads: routeRoads + rings, tuning: tuning)
        let signalNodes = Dictionary(uniqueKeysWithValues: signals.map { ($0.node, $0.data.id) })
        let junctions = junctionData(model: model, owners: ownerOrder, routeRoads: routeRoads, sideRoads: sidePairs, signalAt: signalNodes)
        signals.sort { $0.data.id < $1.data.id }

        // 5. Cameras from the level file (slice scope, OSM-sourced).
        let vans = try vanCameras(level: level, routeRoads: routeRoads, offsets: offsets, startAlong: s0.along, routeLength: routeLength, tuning: tuning)
        let cameras = try cameraData(level: level, projection: projection, routeRoads: routeRoads, opposing: opposing) + vans

        // 6. Cover zones for flyovers and underpasses.
        let cover = coverZones(model: model, near: routeGrid, tuning: tuning)

        // 7. Buildings and shop slots.
        var grid = routeGrid
        for r in opposing + rings + sideRoads { grid.add(line: r.line) }
        let built = buildings(osm: inputs.osm, projection: projection, banned: inputs.banned, grid: grid, level: level, routeGrid: routeGrid, report: &report)

        try checkTaperSurfaces(routeRoads, opposing: opposing, props: props, buildings: built.buildings)

        // 8. Path, signs, bounds.
        let startPose = poseAt(whole: whole, along: s0.along)
        let rd = roadIndexAt(routeRoads, offsets: offsets, along: s0.along)
        let fd = roadIndexAt(routeRoads, offsets: offsets, along: f0.along)
        let rdExtent = rd.road.lineExtent(at: s0.along - offsets[rd.index], margin: 0.5)
        let fdExtent = fd.road.lineExtent(at: f0.along - offsets[fd.index], margin: 0.5)
        let path = RoutePathData(roads: routeRoads.map(\.data.id), start: startPose,
                                 startLine: crossLine(whole.sample(s0.along), left: rdExtent.left, right: rdExtent.right),
                                 finishLine: crossLine(whole.sample(f0.along), left: fdExtent.left, right: fdExtent.right),
                                 checkpointsMetres: [], lengthMetres: q(routeLength))
        let signs = speedSigns(routeRoads: routeRoads)
        let roadData = allRoads.map(\.data)
        let bounds = boundsOf(roads: allRoads, buildings: built.buildings, props: props)

        let verified = level.start.verified && level.finish.verified && (level.lanesVerified ?? false)
            && level.cameras.filter { $0.scope == "slice" }.allSatisfy(\.verified)
        let route = RouteSectionData(
            section: SectionID(level.id), route: RouteID(inputs.routeID), name: level.name, origin: level.start.geo,
            originOffset: .zero,
            provenance: Provenance(attributions: [Provenance.osmAttribution], osmExtractDate: inputs.osm.extractDate,
                                   pipelineVersion: Defaults.pipelineVersion, verified: verified),
            roads: roadData, junctions: junctions, routePath: path, signals: signals.map(\.data), cameras: cameras,
            signs: signs, markings: [], buildings: built.buildings, shopSlots: built.slots, coverZones: cover,
            props: props.sorted { ($0.kind, $0.pose.position.x, $0.pose.position.z) < ($1.kind, $1.pose.position.x, $1.pose.position.z) },
            areas: [], bounds: bounds)
        let cleared = try BridgeClearance.apply(route)
        let v2 = try applyV2(cleared, scenery: scenery, allRoads: allRoads, sideRoads: sidePairs, model: model, report: &report)
        return (v2, report)
    }

    // MARK: - Roads

    static func makeRoad(id: String, role: RoadRole, way w: DWay, points: [Vec3], drivable: Double?, block: String?, tuning: BuildTuning) -> BuiltRoad {
        let line = Polyline(Structures.smoothedHeights(points.map(q)))
        let limit = RoadRules.limitMph(w)
        let data = RoadData(
            id: RoadID(id), roadClass: RoadRules.roadClass(w), role: role, ref: w.tags["ref"] ?? w.tags["name"],
            centreline: line.pts, lanes: RoadRules.lanes(w, tuning: tuning),
            speedLimits: [LimitSpan(fromMetres: 0, toMetres: q(line.total), mph: limit.mph, verified: false)],
            drivableLengthMetres: drivable, blockKind: block, isBusRoute: RoadRules.isBusRoute(w),
            structure: RoadRules.structure(w), kerbs: .init(left: true, right: true),
            source: [SourceRef(kind: .osmWay, id: String(w.id))],
            edges: RoadEdges.profile(w, cls: RoadRules.roadClass(w), structure: RoadRules.structure(w)))
        return BuiltRoad(data: data, line: line, ways: [w.id])
    }

    static func rightOf(_ d: Vec2) -> Vec2 { Vec2(-d.y, d.x) }

    static func crossLine(_ s: (pos: Vec3, dir: Vec2), halfWidth: Double) -> LineSegment {
        let r = rightOf(s.dir) * halfWidth
        return LineSegment(a: q(Vec3(s.pos.x - r.x, s.pos.y, s.pos.z - r.y)), b: q(Vec3(s.pos.x + r.x, s.pos.y, s.pos.z + r.y)))
    }

    static func crossLine(_ s: (pos: Vec3, dir: Vec2), left: Double, right: Double) -> LineSegment {
        let r = rightOf(s.dir)
        return LineSegment(a: q(Vec3(s.pos.x - r.x * left, s.pos.y, s.pos.z - r.y * left)),
                           b: q(Vec3(s.pos.x + r.x * right, s.pos.y, s.pos.z + r.y * right)))
    }

    static func poseAt(whole: Polyline, along: Double) -> Pose {
        let s = whole.sample(along)
        return Pose(position: q(s.pos), yaw: q(yaw(from: s.dir) * 1000) / 1000)
    }

    static func roadIndexAt(_ roads: [BuiltRoad], offsets: [Double], along: Double) -> (road: BuiltRoad, index: Int) {
        var i = 0
        while i < roads.count - 1, offsets[i + 1] <= along { i += 1 }
        return (roads[i], i)
    }

    static func roadAt(_ roads: [BuiltRoad], offsets: [Double], along: Double) -> BuiltRoad {
        roadIndexAt(roads, offsets: offsets, along: along).road
    }

    /// The extra surface of a start taper must be clear: no solid prop, building corner or opposing carriageway on it.
    static func checkTaperSurfaces(_ roads: [BuiltRoad], opposing: [BuiltRoad], props: [PropData], buildings: [BuildingData]) throws {
        for road in roads {
            guard let taper = road.data.startTaper else { continue }
            let steps = 8
            var left: [Vec2] = [], right: [Vec2] = []
            for k in 0...steps {
                let d = taper.lengthMetres * Double(k) / Double(steps)
                let s = road.line.sample(d), e = road.data.drivableEdges(atDistance: d), r = rightOf(s.dir)
                left.append(Vec2(s.pos.x + r.x * e.left, s.pos.z + r.y * e.left))
                right.append(Vec2(s.pos.x + r.x * e.right, s.pos.z + r.y * e.right))
            }
            let outline = left + right.reversed()
            let id = road.data.id.rawValue
            if props.contains(where: { $0.solid && contains(outline, Plan.xz($0.pose.position)) }) {
                throw PipelineError.build("\(id): a solid prop lies on the lane-drop taper")
            }
            if buildings.contains(where: { $0.footprint.contains { contains(outline, $0) } }) {
                throw PipelineError.build("\(id): a building lies on the lane-drop taper")
            }
            if opposing.contains(where: { $0.data.centreline.contains { contains(outline, Plan.xz($0)) } }) {
                throw PipelineError.build("\(id): an opposing road lies on the lane-drop taper")
            }
        }
    }

    /// Where a route road has fewer lanes than the road before it and the two meet, the extra surface closes in
    /// over `laneDropTaperMetres` (or the road length if shorter), half the lost width on each side (D-A19).
    static func applyStartTapers(_ roads: inout [BuiltRoad], tuning: BuildTuning) throws {
        for i in roads.indices.dropFirst() {
            let previous = roads[i - 1], road = roads[i]
            let lost = ((previous.halfWidth - road.halfWidth) * 1000).rounded() / 1000
            guard lost > 1e-9, let a = previous.line.pts.last, let b = road.line.pts.first,
                  (a.x - b.x) * (a.x - b.x) + (a.z - b.z) * (a.z - b.z) < 1 else { continue }
            let length = min(tuning.laneDropTaperMetres, road.line.total)
            guard let taper = StartTaper(leftMetres: lost, rightMetres: lost, lengthMetres: length) else {
                throw PipelineError.build("\(road.data.id.rawValue): lane drop of \(lost * 2) m cannot taper over \(length) m")
            }
            roads[i].data.startTaper = taper
            guard roads[i].data.startTaperFits else { throw PipelineError.build("\(road.data.id.rawValue): the start taper is longer than the drivable road") }
        }
    }

    static func boundsOf(roads: [BuiltRoad], buildings: [BuildingData], props: [PropData]) -> Bounds2 {
        var lo = Vec2(.infinity, .infinity), hi = Vec2(-.infinity, -.infinity)
        func add(_ p: Vec2) { lo = Vec2(min(lo.x, p.x), min(lo.y, p.y)); hi = Vec2(max(hi.x, p.x), max(hi.y, p.y)) }
        for r in roads { for p in r.data.centreline { add(Plan.xz(p)) } }
        for b in buildings { for p in b.footprint { add(p) } }
        for p in props { add(Plan.xz(p.pose.position)) }
        return Bounds2(min: q(lo), max: q(hi))
    }

    static func speedSigns(routeRoads: [BuiltRoad]) -> [SignData] {
        var out: [SignData] = []
        var last = -1
        for r in routeRoads {
            guard let mph = r.data.speedLimits.first?.mph, mph != last else { continue }
            last = mph
            let s = r.line.sample(0)
            let off = rightOf(s.dir) * (r.data.drivableEdges(atDistance: 0).right + 2.5)
            out.append(SignData(kind: .speedLimit, pose: Pose(position: q(Vec3(s.pos.x + off.x, s.pos.y, s.pos.z + off.y)), yaw: q(yaw(from: s.dir))),
                                text: nil, value: mph, source: r.data.source))
        }
        return out
    }
}
