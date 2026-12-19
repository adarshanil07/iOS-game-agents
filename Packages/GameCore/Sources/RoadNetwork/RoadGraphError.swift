// Owner: gameplay-engineer. Why a route file cannot become a road graph (fail closed, never an empty graph).
import CoreContracts

public enum RoadGraphError: Error, Equatable, Sendable {
    /// No section was given.
    case noSections
    /// The section has no route roads, or its `routePath.roads` is empty.
    case emptyRoute(SectionID)
    case unsupportedFormat(section: SectionID, version: Int)
    case duplicateRoad(RoadID)
    /// `routePath.roads` names a road the file does not contain (or one that is not a route road).
    case unknownRoutePathRoad(RoadID)
    /// A road with fewer than two distinct centre-line points, no lanes, or a non-positive lane width.
    case degenerateRoad(RoadID)
    case missingSpeedLimits(RoadID)
    /// A junction link names a road or a lane that does not exist.
    case badLink(JunctionID)
    case invalidRouteLength(SectionID)
}
