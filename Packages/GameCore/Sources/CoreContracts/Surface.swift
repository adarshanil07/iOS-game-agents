// Owner: technical-architect (contract, T-093 C5). Do not edit; ask the architect.
//
// What is under a wheel and where the hard edges are. The road network answers these from route data
// (`RoadData.edges`, junction surfaces, `BarrierData`), so physics, rendering and audio agree on one set of
// widths (D-A19, D-A23). Grip and drag per surface kind are tuning (`SurfaceTuning`), not route data.

/// Kind of ground at a point. Raw values are stable JSON and tuning keys.
public enum RoadSurfaceKind: String, Hashable, Codable, Sendable, CaseIterable {
    /// Running lanes and junction surfaces.
    case asphalt
    /// Painted lines (edge, lane, give-way): slightly less grip when wet, a different tyre sound.
    case line
    /// Hard shoulder or marginal strip outside the edge line: asphalt, drivable.
    case hardShoulder
    /// A raised kerb face/top: a strike (small vertical kick) when crossed, then whatever lies beyond.
    case kerb
    /// Grass or earth verge and the central reservation: low grip, high drag.
    case verge
    /// Loose surface (gravel, run-off, roadworks): lowest grip.
    case gravel
}

/// The surface at one plan-view point.
public struct SurfaceSample: Hashable, Sendable {
    public var kind: RoadSurfaceKind
    /// Surface height (world y) at the point, metres.
    public var height: Double
    /// Unit surface normal, world space (y up). Gives slope pitch and camber.
    public var normal: Vec3
    /// Road the point belongs to, if any (nil on a junction surface or open ground).
    public var road: RoadID?
    public init(kind: RoadSurfaceKind, height: Double, normal: Vec3, road: RoadID?) {
        self.kind = kind; self.height = height; self.normal = normal; self.road = road
    }
}

/// Kinds of solid barrier along roads and on structures. Raw values are route-file values.
public enum BarrierKind: String, Hashable, Codable, Sendable, CaseIterable {
    /// Steel W-beam (Armco) on posts.
    case steelBeam
    /// Concrete step barrier (central reservations of trunk roads).
    case concreteStep
    /// Bridge or flyover parapet.
    case parapet
    /// Retaining wall, building line or tunnel wall.
    case wall
    /// Fence or railing (pedestrian guard rail).
    case fence
    /// Kerbed edge of a raised island (roundabout centre, splitter, gore): low, so GameCore may let a slow car
    /// mount it. The road network derives it from raised `JunctionSurface.islands` (height = the junction's kerb
    /// height); the pipeline may also write it as `BarrierData` for islands outside a junction surface.
    case island
}

/// The nearest barrier line to a query point (`RoadQuerying.barrier(near:maxDistance:)`).
public struct BarrierHit: Hashable, Sendable {
    public var kind: BarrierKind
    /// Closest point on the barrier line (world, y = barrier base).
    public var point: Vec3
    /// Plan-view unit normal of the barrier face, pointing towards the query point (the side the car is on).
    public var normal: Vec2
    /// Plan-view distance from the query point to `point`, metres.
    public var distance: Double
    /// Barrier height above its base, metres.
    public var heightMetres: Double
    public init(kind: BarrierKind, point: Vec3, normal: Vec2, distance: Double, heightMetres: Double) {
        self.kind = kind; self.point = point; self.normal = normal; self.distance = distance; self.heightMetres = heightMetres
    }
}

/// Grip and drag per surface kind. GameCore reads it as part of its tuning (key `surfaces` in `world.json`,
/// owned by the game-designer); every field has a default so files written before M2 still decode.
public struct SurfaceTuning: Hashable, Decodable, Sendable {
    public struct Entry: Hashable, Decodable, Sendable {
        /// Multiplies tyre peak grip (1 = dry asphalt).
        public var grip: Double
        /// Extra rolling drag, m/s^2 at any speed (verge and gravel slow the car).
        public var dragMps2: Double
        public init(grip: Double, dragMps2: Double) { self.grip = grip; self.dragMps2 = dragMps2 }
    }
    /// Keyed by `RoadSurfaceKind.rawValue`. Missing kinds use `defaults`.
    public var entries: [String: Entry]
    /// Vertical speed kick, m/s, when a wheel crosses a kerb (render bounce and the `kerbStrike` event).
    public var kerbStrikeKickMps: Double

    public static let defaults: [RoadSurfaceKind: Entry] = [
        .asphalt: Entry(grip: 1.0, dragMps2: 0),
        .line: Entry(grip: 0.95, dragMps2: 0),
        .hardShoulder: Entry(grip: 0.95, dragMps2: 0.1),
        .kerb: Entry(grip: 0.8, dragMps2: 0.5),
        .verge: Entry(grip: 0.55, dragMps2: 2.5),
        .gravel: Entry(grip: 0.45, dragMps2: 4.0),
    ]
    public static let defaultKerbStrikeKickMps = 0.6

    public init(entries: [String: Entry] = [:], kerbStrikeKickMps: Double = SurfaceTuning.defaultKerbStrikeKickMps) {
        self.entries = entries; self.kerbStrikeKickMps = kerbStrikeKickMps
    }

    /// The tuned entry for a kind, or the built-in default.
    public func entry(for kind: RoadSurfaceKind) -> Entry {
        // Every kind has a default; the fallback keeps the function total if a case is ever added without one.
        entries[kind.rawValue] ?? Self.defaults[kind] ?? Entry(grip: 1, dragMps2: 0)
    }

    private enum CodingKeys: String, CodingKey { case entries, kerbStrikeKickMps }

    /// Decodes `{ "entries": { "verge": { "grip": 0.5, "dragMps2": 2 } }, "kerbStrikeKickMps": 0.6 }`; both keys
    /// optional. An unknown surface key is refused so a typo cannot silently fall back to a default.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let entries = try c.decodeIfPresent([String: Entry].self, forKey: .entries) ?? [:]
        for key in entries.keys.sorted() where RoadSurfaceKind(rawValue: key) == nil {
            throw DecodingError.dataCorruptedError(forKey: .entries, in: c, debugDescription: "unknown surface kind \(key)")
        }
        self.init(entries: entries,
                  kerbStrikeKickMps: try c.decodeIfPresent(Double.self, forKey: .kerbStrikeKickMps) ?? Self.defaultKerbStrikeKickMps)
    }
}
