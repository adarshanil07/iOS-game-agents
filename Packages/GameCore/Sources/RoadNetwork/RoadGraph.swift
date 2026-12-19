// Owner: gameplay-engineer. Starter stub from T-003; the road-network task implements RoadQuerying here.
import CoreContracts

/// Lane graph and spatial queries over one or more loaded route sections.
public struct RoadGraph: Sendable {
    public let sections: [RouteSectionData]
    public init(sections: [RouteSectionData]) { self.sections = sections }
}
