// Owner: technical-architect (contract). Do not edit; ask the architect.
//
// The one rule for where a road's drivable surface ends, left and right. Physics (RoadNetwork), the map
// pipeline and rendering (GameWorld) all use it, so the tarmac you see is the tarmac you can drive on (D-A19).
// Format 2 (T-093 C7, D-A23) extends the same rule outward: drivable = lanes + taper + paved bands (hard shoulder,
// strip); beyond them `EdgeLines` gives the kerb, barrier and outer lines from `RoadData.edges`.

/// Extra surface at the START of a road that has fewer lanes than the road before it. The outer edges begin
/// `leftMetres` / `rightMetres` further out than the lanes and close in, in a straight line, to the normal
/// edges after `lengthMetres`. Written by the map pipeline. An instance is always valid: the initialiser and
/// the decoder refuse anything else.
public struct StartTaper: Hashable, Codable, Sendable {
    /// Steepest taper allowed (metres closed in per metre travelled). It keeps contact with the angled kerb a
    /// scrape: at 60 m/s the speed into the kerb stays under 6 m/s, below `cars.json: scrapeMaxRelativeSpeedMps`.
    public static let maxSlope = 0.1

    /// Extra width beyond the outer lane edges at distance 0, metres, zero or more.
    public let leftMetres: Double
    public let rightMetres: Double
    /// Distance from the road start at which the extra width reaches zero.
    public let lengthMetres: Double

    /// Nil when a value is not finite or is negative, when both sides are zero, when the length is not positive,
    /// or when a side is steeper than `maxSlope`.
    public init?(leftMetres: Double, rightMetres: Double, lengthMetres: Double) {
        guard leftMetres.isFinite, rightMetres.isFinite, lengthMetres.isFinite,
              leftMetres >= 0, rightMetres >= 0, lengthMetres > 0, max(leftMetres, rightMetres) > 0,
              max(leftMetres, rightMetres) <= lengthMetres * Self.maxSlope else { return nil }
        self.leftMetres = leftMetres; self.rightMetres = rightMetres; self.lengthMetres = lengthMetres
    }

    private enum CodingKeys: String, CodingKey { case leftMetres, rightMetres, lengthMetres }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let taper = StartTaper(leftMetres: try c.decode(Double.self, forKey: .leftMetres),
                                     rightMetres: try c.decode(Double.self, forKey: .rightMetres),
                                     lengthMetres: try c.decode(Double.self, forKey: .lengthMetres)) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid start taper"))
        }
        self = taper
    }
}

/// The drivable edges of a road at one distance along it, as offsets from the centre line in metres, positive
/// = right of travel (so `left` is negative).
public struct DrivableEdges: Hashable, Sendable {
    public var left: Double
    public var right: Double
    /// How fast each edge closes in towards the centre line, metres per metre travelled. Zero outside a taper.
    public var leftSlope: Double
    public var rightSlope: Double

    /// `width` is the sum of the lane widths. Distances before the road start count as the start; a distance
    /// at or past the end of the taper (or not a number) gives the normal edges. `pavedLeft`/`pavedRight` are the
    /// paved band widths beyond the lanes (`EdgeSide.pavedWidthMetres`, 0 without edge data). Cheap and
    /// allocation-free.
    public init(width: Double, taper: StartTaper?, atDistance distance: Double,
                pavedLeft: Double = 0, pavedRight: Double = 0) {
        left = -width / 2 - pavedLeft; right = width / 2 + pavedRight
        leftSlope = 0; rightSlope = 0
        guard let taper, distance < taper.lengthMetres else { return }
        let remaining = 1 - max(distance, 0) / taper.lengthMetres
        left -= taper.leftMetres * remaining
        right += taper.rightMetres * remaining
        leftSlope = taper.leftMetres / taper.lengthMetres
        rightSlope = taper.rightMetres / taper.lengthMetres
    }

    /// Unit normal of one edge in plan view, pointing off the road, for a road travelling along the unit vector
    /// `forward` (x, z). In a taper it leans forward by the edge's slope, so a car slides along the angled kerb.
    public func outwardNormal(onRight: Bool, forward: Vec2) -> Vec2 {
        let side = Vec2(-forward.y, forward.x) * (onRight ? 1 : -1)
        let slope = onRight ? rightSlope : leftSlope
        return (side + forward * slope) / (1 + slope * slope).squareRoot()
    }
}

/// Every line across a road at one distance, as offsets from the centre line in metres, positive = right of travel
/// (so left values are negative). Built by `RoadData.edgeLines(atDistance:)`; every value already includes the
/// start taper.
public struct EdgeLines: Hashable, Sendable {
    /// Outer lane edges (the edge line sits here).
    public var laneLeft: Double
    public var laneRight: Double
    /// End of the drivable surface: lanes + paved bands. Same as `RoadData.drivableEdges(atDistance:)`.
    public var drivable: DrivableEdges
    /// Inner face of the first kerb on each side, if any.
    public var kerbLeft: Double?
    public var kerbRight: Double?
    /// Barrier face on each side, if any. Cars cannot pass it.
    public var barrierLeft: Double?
    public var barrierRight: Double?
    /// End of the last band on each side (the lane edge when there are no bands). Beyond it the road data says
    /// nothing: open ground, terrain or another road.
    public var outerLeft: Double
    public var outerRight: Double

    public init(laneLeft: Double, laneRight: Double, drivable: DrivableEdges, kerbLeft: Double?, kerbRight: Double?,
                barrierLeft: Double?, barrierRight: Double?, outerLeft: Double, outerRight: Double) {
        self.laneLeft = laneLeft; self.laneRight = laneRight; self.drivable = drivable
        self.kerbLeft = kerbLeft; self.kerbRight = kerbRight; self.barrierLeft = barrierLeft; self.barrierRight = barrierRight
        self.outerLeft = outerLeft; self.outerRight = outerRight
    }
}

extension RoadData {
    /// Sum of the lane widths: the carriageway without any taper.
    public var laneWidthMetres: Double { lanes.reduce(0) { $0 + $1.widthMetres } }

    /// Where the drivable surface ends at `distance` metres from the road start, including the start taper and,
    /// with format 2 edge data, the paved bands (hard shoulder, strip). Without `edges` this is exactly the M1 rule.
    public func drivableEdges(atDistance distance: Double) -> DrivableEdges {
        DrivableEdges(width: laneWidthMetres, taper: startTaper, atDistance: distance,
                      pavedLeft: edges?.left.pavedWidthMetres ?? 0, pavedRight: edges?.right.pavedWidthMetres ?? 0)
    }

    /// All edge lines at `distance`. Without `edges` (format 1) the drivable, lane and outer lines coincide and
    /// there is no kerb or barrier line (callers keep using `kerbs`).
    public func edgeLines(atDistance distance: Double) -> EdgeLines {
        let lanesOnly = DrivableEdges(width: laneWidthMetres, taper: startTaper, atDistance: distance)
        let left = edges?.left, right = edges?.right
        return EdgeLines(
            laneLeft: lanesOnly.left, laneRight: lanesOnly.right,
            drivable: drivableEdges(atDistance: distance),
            kerbLeft: left?.kerbOffsetMetres.map { lanesOnly.left - $0 },
            kerbRight: right?.kerbOffsetMetres.map { lanesOnly.right + $0 },
            barrierLeft: left?.barrier.map { lanesOnly.left - $0.offsetMetres },
            barrierRight: right?.barrier.map { lanesOnly.right + $0.offsetMetres },
            outerLeft: lanesOnly.left - (left?.totalWidthMetres ?? 0),
            outerRight: lanesOnly.right + (right?.totalWidthMetres ?? 0))
    }

    /// False when the start taper is longer than the drivable road, which would leave a step at the far end.
    /// Decoding refuses such a road; code that builds a `RoadData` checks this itself.
    public var startTaperFits: Bool {
        guard let startTaper else { return true }
        var length = 0.0
        for (a, b) in zip(centreline, centreline.dropFirst()) {
            let dx = b.x - a.x, dz = b.z - a.z
            length += (dx * dx + dz * dz).squareRoot()
        }
        return startTaper.lengthMetres <= min(length, drivableLengthMetres ?? length)
    }
}
