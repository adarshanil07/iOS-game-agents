// Owner: technical-architect (contract, T-093 C6). Do not edit; ask the architect.
//
// Route file format 2 additions (ARCHITECTURE 7.2). Every field below is optional in the JSON: a format 1 file
// decodes with all of them nil/empty, and a format 2 file written by an older pipeline step may leave any of them
// out. Readers must treat "absent" as "unknown", never as "none": e.g. a road without `edges` keeps the M1 rule
// (lanes only, kerbs from `RoadData.kerbs`), it does not mean "no kerb".
//
// Plan-view outlines are counter-clockwise seen from above unless stated; heights are world y in metres.

// MARK: - Road edge profile

/// One strip running alongside the carriageway, outward from the outer lane edge.
public struct EdgeBand: Hashable, Codable, Sendable {
    public enum Kind: String, Hashable, Codable, Sendable, CaseIterable {
        /// Hard shoulder (motorway/trunk): paved, drivable, part of the drivable edges.
        case hardShoulder
        /// Marginal strip between the edge line and the kerb or verge: paved, drivable.
        case strip
        /// Kerb: a raised step of `heightMetres`; crossing it is a kerb strike.
        case kerb
        /// Grass or earth verge, central reservation planting.
        case verge
        /// Footway (pavement) behind a kerb.
        case footway
        /// Loose run-off.
        case gravel
    }

    public let kind: Kind
    /// Width across the road, metres, > 0.
    public let widthMetres: Double
    /// Height of the band's top above the carriageway edge, metres (kerb/footway ~0.12, verge 0). May be negative
    /// for a verge that falls away (the terrain grid then takes over).
    public let heightMetres: Double

    /// Nil when a value is not finite, the width is not positive, or the height is beyond ±`maxStepMetres`.
    public init?(kind: Kind, widthMetres: Double, heightMetres: Double = 0) {
        guard widthMetres.isFinite, heightMetres.isFinite, widthMetres > 0,
              abs(heightMetres) <= Self.maxStepMetres else { return nil }
        self.kind = kind; self.widthMetres = widthMetres; self.heightMetres = heightMetres
    }

    /// Largest step a band may have. Anything taller is a barrier or a wall, not a band.
    public static let maxStepMetres = 0.5

    /// True for paved bands a car drives on at full speed (they widen `drivableEdges`).
    public var isPaved: Bool { kind == .hardShoulder || kind == .strip }

    /// The surface physics reports on this band.
    public var surfaceKind: RoadSurfaceKind {
        switch kind {
        case .hardShoulder, .strip: .hardShoulder
        case .kerb: .kerb
        case .verge, .footway: .verge
        case .gravel: .gravel
        }
    }

    private enum CodingKeys: String, CodingKey { case kind, widthMetres, heightMetres }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let band = EdgeBand(kind: try c.decode(Kind.self, forKey: .kind),
                                  widthMetres: try c.decode(Double.self, forKey: .widthMetres),
                                  heightMetres: try c.decodeIfPresent(Double.self, forKey: .heightMetres) ?? 0) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid edge band"))
        }
        self = band
    }
}

/// A solid barrier placed along one side of a road.
public struct BarrierPlacement: Hashable, Codable, Sendable {
    public let kind: BarrierKind
    /// Distance of the barrier face from the outer lane edge (outward), metres, >= 0.
    public let offsetMetres: Double
    /// Height above the carriageway, metres, > 0.
    public let heightMetres: Double

    public init?(kind: BarrierKind, offsetMetres: Double, heightMetres: Double) {
        guard offsetMetres.isFinite, heightMetres.isFinite, offsetMetres >= 0, heightMetres > 0 else { return nil }
        self.kind = kind; self.offsetMetres = offsetMetres; self.heightMetres = heightMetres
    }

    private enum CodingKeys: String, CodingKey { case kind, offsetMetres, heightMetres }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let value = BarrierPlacement(kind: try c.decode(BarrierKind.self, forKey: .kind),
                                           offsetMetres: try c.decode(Double.self, forKey: .offsetMetres),
                                           heightMetres: try c.decode(Double.self, forKey: .heightMetres)) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid barrier placement"))
        }
        self = value
    }
}

/// What lies beyond the lanes on one side of a road (travel direction), in order outward.
public struct EdgeSide: Hashable, Codable, Sendable {
    /// Solid white edge line painted on the outer lane edge.
    public var edgeLine: Bool
    /// Bands outward from the outer lane edge. Empty = the lanes end at a bare edge.
    public var bands: [EdgeBand]
    /// Solid barrier on this side, if any. It may sit inside the bands (e.g. a step barrier on the verge).
    public var barrier: BarrierPlacement?

    public init(edgeLine: Bool, bands: [EdgeBand], barrier: BarrierPlacement?) {
        self.edgeLine = edgeLine; self.bands = bands; self.barrier = barrier
    }

    /// Paved width (hard shoulder and strips) touching the lane edge, before the first unpaved band.
    public var pavedWidthMetres: Double {
        var width = 0.0
        for band in bands {
            guard band.isPaved else { break }
            width += band.widthMetres
        }
        return width
    }

    /// Distance of the first kerb's inner face from the outer lane edge, if there is a kerb.
    public var kerbOffsetMetres: Double? {
        var offset = 0.0
        for band in bands {
            if band.kind == .kerb { return offset }
            offset += band.widthMetres
        }
        return nil
    }

    /// Total width of all bands.
    public var totalWidthMetres: Double { bands.reduce(0) { $0 + $1.widthMetres } }

    /// Band under a point `metresOut` beyond the outer lane edge (0 = on the edge). Nil inside the lanes
    /// (negative) or beyond the last band.
    public func band(atOffset metresOut: Double) -> EdgeBand? {
        guard metresOut >= 0 else { return nil }
        var start = 0.0
        for band in bands {
            if metresOut < start + band.widthMetres { return band }
            start += band.widthMetres
        }
        return nil
    }
}

/// Left and right edge profiles of a road (travel direction). Written by the map pipeline from OSM
/// `shoulder`, `sidewalk`, `kerb`, `barrier` and defaults by road class (`world.json`).
public struct EdgeProfile: Hashable, Codable, Sendable {
    public var left: EdgeSide
    public var right: EdgeSide
    public init(left: EdgeSide, right: EdgeSide) { self.left = left; self.right = right }
}

// MARK: - Junction surfaces

/// The paved area of a junction as one polygon, so arms butt-join it instead of overlapping (T-092 §2).
/// Road ribbons end where they meet the outline.
public struct JunctionSurface: Hashable, Codable, Sendable {
    /// A raised (kerbed) or painted island inside the surface: roundabout centre, splitter island.
    public struct Island: Hashable, Codable, Sendable {
        /// Plan-view outline (y = carriageway height at the island), clockwise seen from above (a hole).
        public var outline: [Vec3]
        /// True = kerbed and solid to cars (a wall at speed); false = painted (hatching), drivable.
        public var raised: Bool
        public init(outline: [Vec3], raised: Bool) { self.outline = outline; self.raised = raised }
    }

    /// Outer edge of the junction's carriageway, counter-clockwise seen from above, y = surface height.
    /// At least 3 points; not closed (the last point joins the first).
    public let outline: [Vec3]
    public let islands: [Island]
    /// Kerb height around the outline where it is not a road mouth, metres (0 = flush).
    public let kerbHeightMetres: Double

    /// Nil when the outline or an island has fewer than 3 points, a coordinate is not finite, or the kerb height
    /// is negative or not finite.
    public init?(outline: [Vec3], islands: [Island], kerbHeightMetres: Double) {
        func valid(_ points: [Vec3]) -> Bool {
            points.count >= 3 && points.allSatisfy { $0.x.isFinite && $0.y.isFinite && $0.z.isFinite }
        }
        guard valid(outline), islands.allSatisfy({ valid($0.outline) }),
              kerbHeightMetres.isFinite, kerbHeightMetres >= 0 else { return nil }
        self.outline = outline; self.islands = islands; self.kerbHeightMetres = kerbHeightMetres
    }

    private enum CodingKeys: String, CodingKey { case outline, islands, kerbHeightMetres }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let value = JunctionSurface(outline: try c.decode([Vec3].self, forKey: .outline),
                                          islands: try c.decodeIfPresent([Island].self, forKey: .islands) ?? [],
                                          kerbHeightMetres: try c.decodeIfPresent(Double.self, forKey: .kerbHeightMetres) ?? 0) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid junction surface"))
        }
        self = value
    }
}

// MARK: - Structures

/// Flyovers, bridges, underpasses and tunnels as geometry, so GameWorld draws them from data instead of guessing
/// (T-092 §2). Cover from the air stays in `CoverZoneData` (rules); these are for rendering and line of sight.
public struct StructureData: Hashable, Codable, Sendable {
    /// A bridge or flyover deck: a slab under one or more roads.
    public struct Deck: Hashable, Codable, Sendable {
        /// Plan-view outline, counter-clockwise from above.
        public var outline: [Vec2]
        /// Height of the deck's top surface (the road surface) along the deck: the surface follows the roads it
        /// carries; this is the lowest top height, for clearance and line-of-sight checks.
        public var topHeightMetres: Double
        /// Slab thickness below the top, metres.
        public var thicknessMetres: Double
        /// Roads the deck carries.
        public var roads: [RoadID]
        /// Parapet on the deck edges, if any.
        public var parapet: BarrierKind?
        public var source: [SourceRef]
        public init(outline: [Vec2], topHeightMetres: Double, thicknessMetres: Double, roads: [RoadID],
                    parapet: BarrierKind?, source: [SourceRef]) {
            self.outline = outline; self.topHeightMetres = topHeightMetres; self.thicknessMetres = thicknessMetres
            self.roads = roads; self.parapet = parapet; self.source = source
        }
    }

    /// A pier (column) under a deck.
    public struct Pier: Hashable, Codable, Sendable {
        /// Centre of the pier base (y = ground).
        public var base: Vec3
        /// Height from the base to the deck underside.
        public var heightMetres: Double
        /// Plan size: x = across the deck, y = along it.
        public var size: Vec2
        public var yaw: Double
        public init(base: Vec3, heightMetres: Double, size: Vec2, yaw: Double) {
            self.base = base; self.heightMetres = heightMetres; self.size = size; self.yaw = yaw
        }
    }

    /// A vertical wall: retaining wall of a cutting, abutment, tunnel side wall.
    public struct Wall: Hashable, Codable, Sendable {
        public enum Kind: String, Hashable, Codable, Sendable { case retaining, abutment, tunnel }
        public var kind: Kind
        /// Base line of the wall's road-facing side (y = bottom of the wall).
        public var line: [Vec3]
        public var heightMetres: Double
        public init(kind: Kind, line: [Vec3], heightMetres: Double) {
            self.kind = kind; self.line = line; self.heightMetres = heightMetres
        }
    }

    /// A tunnel or underpass mouth.
    public struct Portal: Hashable, Codable, Sendable {
        /// Centre of the mouth at road level, facing out of the tunnel (yaw convention of `Geometry.swift`).
        public var pose: Pose
        public var widthMetres: Double
        public var heightMetres: Double
        public init(pose: Pose, widthMetres: Double, heightMetres: Double) {
            self.pose = pose; self.widthMetres = widthMetres; self.heightMetres = heightMetres
        }
    }

    public var decks: [Deck]
    public var piers: [Pier]
    public var walls: [Wall]
    public var portals: [Portal]

    public init(decks: [Deck] = [], piers: [Pier] = [], walls: [Wall] = [], portals: [Portal] = []) {
        self.decks = decks; self.piers = piers; self.walls = walls; self.portals = portals
    }

    public static let empty = StructureData()
    public var isEmpty: Bool { decks.isEmpty && piers.isEmpty && walls.isEmpty && portals.isEmpty }

    private enum CodingKeys: String, CodingKey { case decks, piers, walls, portals }

    /// Every list is optional in the JSON (absent = empty).
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(decks: try c.decodeIfPresent([Deck].self, forKey: .decks) ?? [],
                  piers: try c.decodeIfPresent([Pier].self, forKey: .piers) ?? [],
                  walls: try c.decodeIfPresent([Wall].self, forKey: .walls) ?? [],
                  portals: try c.decodeIfPresent([Portal].self, forKey: .portals) ?? [])
    }
}

// MARK: - Barriers

/// A barrier as a polyline in the world, for barriers not tied to one road side (gores, roundabout islands,
/// structure parapets the pipeline resolves to lines). Road-side barriers may instead be `EdgeSide.barrier`;
/// `RoadQuerying.barrier(near:maxDistance:)` answers for both.
public struct BarrierData: Hashable, Codable, Sendable {
    public var kind: BarrierKind
    /// Base line (y = base height), at least 2 points.
    public var line: [Vec3]
    public var heightMetres: Double
    public var source: [SourceRef]
    public init(kind: BarrierKind, line: [Vec3], heightMetres: Double, source: [SourceRef]) {
        self.kind = kind; self.line = line; self.heightMetres = heightMetres; self.source = source
    }
}

// MARK: - Terrain

/// A coarse ground height grid, so verges slope down from embankments instead of floating. Flat (0) by default;
/// the pipeline raises or lowers cells only to meet embankments and cuttings.
public struct TerrainData: Hashable, Codable, Sendable {
    /// Plan-view position of the grid's first sample (min x, min z).
    public let origin: Vec2
    /// Distance between samples, metres, > 0.
    public let cellMetres: Double
    /// Samples along x and along z, each >= 2.
    public let columns: Int
    public let rows: Int
    /// Ground heights, row-major: index = row * columns + column, row along +z.
    public let heights: [Double]

    /// Nil when the grid is smaller than 2 × 2, the cell size is not positive, the height count is not
    /// `rows * columns`, or a value is not finite.
    public init?(origin: Vec2, cellMetres: Double, columns: Int, rows: Int, heights: [Double]) {
        guard origin.x.isFinite, origin.y.isFinite, cellMetres.isFinite, cellMetres > 0, columns >= 2, rows >= 2,
              heights.count == columns * rows, heights.allSatisfy(\.isFinite) else { return nil }
        self.origin = origin; self.cellMetres = cellMetres; self.columns = columns; self.rows = rows; self.heights = heights
    }

    /// Bilinear ground height at a plan-view point; points outside the grid clamp to its edge.
    public func height(atX x: Double, z: Double) -> Double {
        let fx = min(max((x - origin.x) / cellMetres, 0), Double(columns - 1))
        let fz = min(max((z - origin.y) / cellMetres, 0), Double(rows - 1))
        let c0 = min(Int(fx), columns - 2), r0 = min(Int(fz), rows - 2)
        let tx = fx - Double(c0), tz = fz - Double(r0)
        let h00 = heights[r0 * columns + c0], h10 = heights[r0 * columns + c0 + 1]
        let h01 = heights[(r0 + 1) * columns + c0], h11 = heights[(r0 + 1) * columns + c0 + 1]
        let near = h00 + (h10 - h00) * tx, far = h01 + (h11 - h01) * tx
        return near + (far - near) * tz
    }

    private enum CodingKeys: String, CodingKey { case origin, cellMetres, columns, rows, heights }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        guard let value = TerrainData(origin: try c.decode(Vec2.self, forKey: .origin),
                                      cellMetres: try c.decode(Double.self, forKey: .cellMetres),
                                      columns: try c.decode(Int.self, forKey: .columns), rows: try c.decode(Int.self, forKey: .rows),
                                      heights: try c.decode([Double].self, forKey: .heights)) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath, debugDescription: "Invalid terrain grid"))
        }
        self = value
    }
}
