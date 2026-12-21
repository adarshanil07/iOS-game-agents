// Owner: gameplay-engineer. Turns route sections into the flat arrays RoadGraph queries.
import CoreContracts
import Foundation

struct BuiltGraph {
    var routeLength: Double
    var startPose: Pose
    var cameras: [CameraData]
    var signals: [SignalData]
    var junctions: [JunctionData]
    var records: [RoadRecord]
    var roadIndex: [RoadID: Int]
    var segments: ContiguousArray<Segment>
    var laneOffsets: ContiguousArray<Double>
    var roadGrid: SpatialGrid
    var solids: ContiguousArray<Solid>
    var solidPoints: ContiguousArray<Vec2>
    var solidGrid: SpatialGrid
    var opposing: [RoadID: [RoadID]]
    var junctionAreas: ContiguousArray<JunctionArea>
    var junctionPoints: ContiguousArray<Vec2>
    var junctionIslands: ContiguousArray<IslandArea>
    var junctionGrid: SpatialGrid
    var barrierSegs: ContiguousArray<BarrierSeg>
    var barrierGrid: SpatialGrid
}

struct RoadGraphBuilder {
    private var records: [RoadRecord] = []
    private var roadIndex: [RoadID: Int] = [:]
    private var segments = ContiguousArray<Segment>()
    private var laneOffsets = ContiguousArray<Double>()
    private var solids = ContiguousArray<Solid>()
    private var solidPoints = ContiguousArray<Vec2>()
    private var cameras: [CameraData] = []
    private var signals: [SignalData] = []
    private var junctions: [JunctionData] = []
    private var routeLength = 0.0
    private var startPose: Pose?
    var junctionAreas = ContiguousArray<JunctionArea>()
    var junctionPoints = ContiguousArray<Vec2>()
    var junctionIslands = ContiguousArray<IslandArea>()
    var barrierSegs = ContiguousArray<BarrierSeg>()
    private var pendingLinks: [(JunctionID, LaneLink)] = []

    mutating func add(_ original: RouteSectionData) throws {
        guard RouteSectionData.supportedFormatVersions.contains(original.formatVersion) else {
            throw RoadGraphError.unsupportedFormat(section: original.section, version: original.formatVersion)
        }
        guard !original.routePath.roads.isEmpty, original.routePath.lengthMetres > 0 else {
            throw original.routePath.roads.isEmpty ? RoadGraphError.emptyRoute(original.section)
                                                   : RoadGraphError.invalidRouteLength(original.section)
        }
        let s = original.shiftedToRouteOrigin()
        let sectionBase = routeLength
        let signalStops = Self.firstStopPerRoad(s.signals)

        let firstRecord = records.count
        for road in s.roads { try addRoad(road, stop: signalStops[road.id]) }
        // Route offsets: chain the route-path roads from the section base.
        var offset = sectionBase
        for id in s.routePath.roads {
            guard let i = roadIndex[id], i >= firstRecord, records[i].role == .route else {
                throw RoadGraphError.unknownRoutePathRoad(id)
            }
            records[i].routeOffset = offset
            offset += records[i].length
        }
        routeLength += s.routePath.lengthMetres
        if startPose == nil { startPose = s.routePath.start }
        for j in s.junctions { for l in j.links { pendingLinks.append((j.id, l)) } }
        junctions += s.junctions; signals += s.signals; cameras += s.cameras
        addSolids(s)
        addJunctionAreas(s.junctions, firstIndex: junctions.count - s.junctions.count)
        addBarriers(s)
    }

    private mutating func addRoad(_ road: RoadData, stop: StopRef?) throws {
        guard roadIndex[road.id] == nil else { throw RoadGraphError.duplicateRoad(road.id) }
        guard !road.lanes.isEmpty, road.lanes.allSatisfy({ $0.widthMetres > 0 }) else { throw RoadGraphError.degenerateRoad(road.id) }
        guard !road.speedLimits.isEmpty else { throw RoadGraphError.missingSpeedLimits(road.id) }
        let width = road.lanes.reduce(0) { $0 + $1.widthMetres }
        let left = -width / 2
        var offsets: [Double] = []
        var run = left
        for lane in road.lanes { offsets.append(run + lane.widthMetres / 2); run += lane.widthMetres }

        let index = records.count, firstSeg = segments.count, firstLane = laneOffsets.count
        var cum = 0.0
        let pts = road.centreline
        var pieces: [Segment] = []
        if pts.count >= 2 {
            for k in 0..<(pts.count - 1) {
                let a = pts[k], b = pts[k + 1]
                let dx = b.x - a.x, dz = b.z - a.z
                let len = (dx * dx + dz * dz).squareRoot()
                if len < 1e-6 { continue }
                pieces.append(Segment(ax: a.x, az: a.z, ay: a.y, bx: b.x, bz: b.z, by: b.y, dx: dx / len, dz: dz / len,
                                      len: len, usable: len, cum: cum, yaw: DMath.atan2(-dx, -dz), mitreAx: -dz / len, mitreAz: dx / len, mitreBx: -dz / len, mitreBz: dx / len, road: Int32(index),
                                      isRoute: road.role == .route, leftEdge: left, rightEdge: left + width,
                                      laneStart: Int32(firstLane), laneCount: Int32(offsets.count),
                                      taper: cum < (road.startTaper?.lengthMetres ?? 0) ? road.startTaper : nil))
                cum += len
            }
        }
        guard !pieces.isEmpty else { throw RoadGraphError.degenerateRoad(road.id) }
        // Mitre the corners: one vector per vertex, shared by the two segments that meet there.
        let mitres = RoadOffset.mitres(pieces.map { (x: $0.ax, z: $0.az) } + [(x: pieces[pieces.count - 1].bx, z: pieces[pieces.count - 1].bz)])
        for k in pieces.indices {
            pieces[k].mitreAx = mitres[k].x; pieces[k].mitreAz = mitres[k].z
            pieces[k].mitreBx = mitres[k + 1].x; pieces[k].mitreBz = mitres[k + 1].z
        }
        let drivable = Swift.min(cum, road.drivableLengthMetres ?? cum)
        for var p in pieces { p.usable = Swift.max(0, Swift.min(p.len, drivable - p.cum)); segments.append(p) }
        laneOffsets.append(contentsOf: offsets)
        roadIndex[road.id] = index
        records.append(RoadRecord(id: road.id, role: road.role, firstSegment: firstSeg, segmentCount: pieces.count, length: cum,
                                  drivableLength: drivable, lanes: road.lanes.map { LaneInfo(kind: $0.kind, widthMetres: $0.widthMetres) },
                                  laneOffsets: offsets, limits: road.speedLimits.sorted { $0.fromMetres < $1.fromMetres },
                                  routeOffset: nil, successors: Array(repeating: [], count: road.lanes.count), stop: stop, edges: road.edges))
    }

    private static func firstStopPerRoad(_ signals: [SignalData]) -> [RoadID: StopRef] {
        var out: [RoadID: StopRef] = [:]
        for signal in signals {
            for line in signal.stopLines where out[line.road].map({ line.distance < $0.distance }) ?? true {
                out[line.road] = StopRef(id: signal.id, distance: line.distance)
            }
        }
        return out
    }

    private mutating func addSolids(_ s: RouteSectionData) {
        func push(_ pts: [Vec2], yLo: Double, yHi: Double, clearance: Double, zone: Bool) {
            guard pts.count >= 3 else { return }
            var minX = Double.infinity, minZ = Double.infinity, maxX = -Double.infinity, maxZ = -Double.infinity
            for p in pts { minX = Swift.min(minX, p.x); maxX = Swift.max(maxX, p.x); minZ = Swift.min(minZ, p.y); maxZ = Swift.max(maxZ, p.y) }
            solids.append(Solid(start: Int32(solidPoints.count), count: Int32(pts.count), minX: minX, minZ: minZ, maxX: maxX, maxZ: maxZ,
                                yLo: yLo, yHi: yHi, clearance: clearance, isZone: zone))
            solidPoints.append(contentsOf: pts)
        }
        for b in s.buildings { push(b.footprint, yLo: b.baseHeight, yHi: b.baseHeight + b.heightMetres, clearance: 0, zone: false) }
        for z in s.coverZones { push(z.outline, yLo: z.clearanceHeight, yHi: z.deckHeight, clearance: z.clearanceHeight, zone: true) }
    }

    mutating func finish() throws -> BuiltGraph {
        guard let startPose else { throw RoadGraphError.noSections }
        for (jid, link) in pendingLinks {
            guard let f = roadIndex[link.from.road], let t = roadIndex[link.to.road],
                  link.from.lane >= 0, link.from.lane < records[f].lanes.count,
                  link.to.lane >= 0, link.to.lane < records[t].lanes.count else { throw RoadGraphError.badLink(jid) }
            // A side road cut short by a block leads nowhere.
            if records[f].drivableLength < records[f].length - 1e-6 { continue }
            if !records[f].successors[link.from.lane].contains(link.to) { records[f].successors[link.from.lane].append(link.to) }
        }
        // Scenery is visible but never drivable: keep it out of the locate grid.
        let driveBoxes: [Box?] = segments.map { s in
            if records[Int(s.road)].role == .scenery { return nil }
            var h = Swift.max(abs(s.leftEdge), abs(s.rightEdge))
            if let e = records[Int(s.road)].edges { h = Swift.max(abs(s.leftEdge) + e.left.totalWidthMetres, abs(s.rightEdge) + e.right.totalWidthMetres) }
            if let t = s.taper { h += Swift.max(t.leftMetres, t.rightMetres) }
            return Box(minX: Swift.min(s.ax, s.bx) - h, minZ: Swift.min(s.az, s.bz) - h, maxX: Swift.max(s.ax, s.bx) + h, maxZ: Swift.max(s.az, s.bz) + h)
        }
        let solidBoxes: [Box?] = solids.map { Box(minX: $0.minX, minZ: $0.minZ, maxX: $0.maxX, maxZ: $0.maxZ) }
        return BuiltGraph(routeLength: routeLength, startPose: startPose, cameras: cameras, signals: signals, junctions: junctions,
                          records: records, roadIndex: roadIndex, segments: segments, laneOffsets: laneOffsets,
                          roadGrid: SpatialGrid(boxes: driveBoxes, cell: 40),
                          solids: solids, solidPoints: solidPoints, solidGrid: SpatialGrid(boxes: solidBoxes, cell: 64),
                          opposing: findOpposing(),
                          junctionAreas: junctionAreas, junctionPoints: junctionPoints, junctionIslands: junctionIslands,
                          junctionGrid: SpatialGrid(boxes: junctionBoxes(), cell: 40),
                          barrierSegs: barrierSegs, barrierGrid: SpatialGrid(boxes: barrierBoxes(), cell: 40))
    }

    /// Route roads and `.opposing` roads that run alongside each other in the opposite direction.
    private func findOpposing() -> [RoadID: [RoadID]] {
        var out: [RoadID: [RoadID]] = [:]
        for r in records where r.role == .route {
            for o in records where o.role == .opposing {
                let n = o.segmentCount
                let probes = [o.firstSegment, o.firstSegment + n / 2, o.firstSegment + n - 1]
                var hits = 0
                for si in probes {
                    let p = segments[si]
                    let mx = (p.ax + p.bx) / 2, mz = (p.az + p.bz) / 2
                    for k in r.firstSegment..<(r.firstSegment + r.segmentCount) {
                        let q = segments[k]
                        let ux = Swift.min(Swift.max((mx - q.ax) * q.dx + (mz - q.az) * q.dz, 0), q.len)
                        let cx = q.ax + q.dx * ux - mx, cz = q.az + q.dz * ux - mz
                        if cx * cx + cz * cz < 30 * 30, p.dx * q.dx + p.dz * q.dz < -0.5 { hits += 1; break }
                    }
                }
                if hits >= 2 { out[r.id, default: []].append(o.id); out[o.id, default: []].append(r.id) }
            }
        }
        return out
    }
}
