// Owner: gameplay-engineer. Starter stub from T-003; the road-network task implements RoadQuerying here.
import CoreContracts

/// Lane graph and spatial queries over one or more loaded route sections (in route order).
public struct RoadGraph: Sendable {
    public let sections: [RouteSectionData]
    public init(sections: [RouteSectionData]) { self.sections = sections }

    /// Start to finish over every loaded section, from each file's `routePath.lengthMetres`.
    public var routeLengthMetres: Double { sections.reduce(0) { $0 + $1.routePath.lengthMetres } }

    /// Spawn pose from the first section's route path; nil when nothing is loaded.
    public var startPose: Pose? { sections.first?.routePath.start }
}
