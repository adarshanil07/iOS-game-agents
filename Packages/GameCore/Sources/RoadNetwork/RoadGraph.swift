// Owner: gameplay-engineer. T-022: the lane graph and spatial queries over loaded route sections.
import CoreContracts
import Foundation

/// Lane graph and spatial queries over one or more loaded route sections (in route order).
///
/// Built once from route files, then read-only. Queries (`locate`, `pose`, `routePosition`, `lineOfSight`,
/// `isUnderCover`, limits, signals) do not allocate: they walk flat arrays and a uniform grid.
/// Conventions: distances are metres along a road's centre line; lane 0 is the left-most lane; lateral
/// offsets are positive to the right of travel. Heights matter: a point is matched to the road surface
/// nearest in 3D, so a flyover and the road under it are told apart when the caller supplies `y`.
public struct RoadGraph: RoadQuerying {
    /// Limit returned for a road id the graph does not know (never for a known road).
    public static let unknownRoadLimitMph = 30

    public let sections: [RouteSectionData]
    public let routeLengthMetres: Double
    public let startPose: Pose
    public let cameras: [CameraData]
    public let signals: [SignalData]
    public let junctions: [JunctionData]

    let records: [RoadRecord]
    let roadIndex: [RoadID: Int]
    let segments: ContiguousArray<Segment>
    let laneOffsets: ContiguousArray<Double>
    let roadGrid: SpatialGrid
    let solids: ContiguousArray<Solid>
    let solidPoints: ContiguousArray<Vec2>
    let solidGrid: SpatialGrid
    let opposing: [RoadID: [RoadID]]
    let junctionAreas: ContiguousArray<JunctionArea>
    let junctionPoints: ContiguousArray<Vec2>
    let junctionIslands: ContiguousArray<IslandArea>
    let junctionGrid: SpatialGrid
    let barrierSegs: ContiguousArray<BarrierSeg>
    let barrierGrid: SpatialGrid

    /// Builds the graph. Throws `RoadGraphError` for an empty route or inconsistent data.
    public init(sections: [RouteSectionData]) throws {
        guard !sections.isEmpty else { throw RoadGraphError.noSections }
        var builder = RoadGraphBuilder()
        for section in sections { try builder.add(section) }
        let built = try builder.finish()
        self.sections = sections
        routeLengthMetres = built.routeLength; startPose = built.startPose; cameras = built.cameras
        signals = built.signals; junctions = built.junctions
        records = built.records; roadIndex = built.roadIndex; segments = built.segments
        laneOffsets = built.laneOffsets; roadGrid = built.roadGrid
        solids = built.solids; solidPoints = built.solidPoints; solidGrid = built.solidGrid
        opposing = built.opposing
        junctionAreas = built.junctionAreas; junctionPoints = built.junctionPoints; junctionIslands = built.junctionIslands
        junctionGrid = built.junctionGrid; barrierSegs = built.barrierSegs; barrierGrid = built.barrierGrid
    }

    /// Decodes one route file (`data/routes/<section>.route.json`) and builds the graph.
    public init(routeFile data: Data) throws {
        try self.init(sections: [try JSONDecoder().decode(RouteSectionData.self, from: data)])
    }

    // MARK: Road data

    public func length(of road: RoadID) -> Double { roadIndex[road].map { records[$0].drivableLength } ?? 0 }
    /// Full length of the centre line, including any part beyond a side-road block.
    public func geometricLength(of road: RoadID) -> Double { roadIndex[road].map { records[$0].length } ?? 0 }
    public func lanes(of road: RoadID) -> [LaneInfo] { roadIndex[road].map { records[$0].lanes } ?? [] }
    public func role(of road: RoadID) -> RoadRole? { roadIndex[road].map { records[$0].role } }
    /// Distance along the route at the start of a route road; nil for other roads.
    public func routeOffset(of road: RoadID) -> Double? { roadIndex[road].flatMap { records[$0].routeOffset } }
    /// Roads of the other carriageway running beside `road` (route roads and their opposing pieces).
    public func opposingRoads(of road: RoadID) -> [RoadID] { opposing[road] ?? [] }
    /// Every road id in the graph, in file order.
    public var roadIDs: [RoadID] { records.map(\.id) }

    public func successors(of lane: LaneRef) -> [LaneRef] {
        guard let i = roadIndex[lane.road], lane.lane >= 0, lane.lane < records[i].successors.count else { return [] }
        return records[i].successors[lane.lane]
    }

    public func speedLimitMph(on road: RoadID, atDistance distance: Double) -> Int {
        guard let i = roadIndex[road] else { return Self.unknownRoadLimitMph }
        let spans = records[i].limits
        var lo = 0, hi = spans.count - 1
        while lo < hi {
            let mid = (lo + hi + 1) / 2
            if spans[mid].fromMetres <= distance { lo = mid } else { hi = mid - 1 }
        }
        return spans[lo].mph
    }

    public func signal(controlling lane: LaneRef) -> (id: SignalID, stopLineDistance: Double)? {
        guard let i = roadIndex[lane.road], lane.lane >= 0, lane.lane < records[i].lanes.count,
              let stop = records[i].stop else { return nil }
        return (stop.id, stop.distance)
    }
}
