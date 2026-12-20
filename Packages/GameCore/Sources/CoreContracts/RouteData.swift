// Owner: technical-architect (contract). Do not edit; ask the architect.
//
// Built route file schema: `data/routes/<sectionId>.route.json`, produced by `tools/MapPipeline` from
// OpenStreetMap + `data/levels/*.json`, read by GameCore (rules) and GameWorld (meshes). One file per
// section. A new road or section is a new file plus a `data/levels` entry: data, not code.
//
// Privacy/IP rule (docs/SECURITY.md 10-11b): this schema has NO field for a shop, brand or operator name.
// Shops are `ShopSlotData` that point at a `SpinOffID`. The pipeline builds these structs from an
// allow-list of OSM tags, so a real shop name has nowhere to go.

/// Top-level route section file.
public struct RouteSectionData: Hashable, Codable, Sendable {
    /// Bumped on any schema change; loaders reject versions outside `supportedFormatVersions`.
    /// 2 (T-093): adds edge profiles, carriageway pairing, junction surfaces, structures, barriers, terrain and
    /// more marking kinds, all optional (RouteDataV2.swift).
    public static let currentFormatVersion = 2
    /// Versions this build reads. Format 1 (the M1 files) is accepted during M2 only; its v2 fields decode as
    /// absent. Dropping 1 is a contract change once every bundled route file is format 2.
    public static let supportedFormatVersions: ClosedRange<Int> = 1...2

    public var formatVersion: Int
    public var section: SectionID
    public var route: RouteID
    /// Display name (a road/place name, e.g. "Charlie Brown's to Crooked Billet").
    public var name: String
    /// Projection origin. Local metres = equirectangular projection around this point (error < 1 cm over
    /// 10 km at London's latitude; fine for 2 to 6 km sections).
    public var origin: GeoPoint
    /// Offset of this section's origin from the route's first section origin, for full-route runs.
    public var originOffset: Vec3
    public var provenance: Provenance
    public var roads: [RoadData]
    public var junctions: [JunctionData]
    /// The path a run follows, in order: start line, the route-carriageway roads, finish line, checkpoints.
    public var routePath: RoutePathData
    public var signals: [SignalData]
    public var cameras: [CameraData]
    public var signs: [SignData]
    /// Special markings not derivable from lanes (yellow boxes, hatching, bus-lane text, keep clear).
    public var markings: [MarkingData]
    public var buildings: [BuildingData]
    public var shopSlots: [ShopSlotData]
    /// Areas under cover from the air: flyovers, bridges, underpasses, tunnels (R-POL-6).
    public var coverZones: [CoverZoneData]
    /// Static props: barriers, side-road blocks, street furniture, trees.
    public var props: [PropData]
    /// Ground/terrain patches outside the roads (parks, verges, car parks), as polygons.
    public var areas: [AreaData]
    /// Plan-view bounds of everything in the file (min x, min z, max x, max z).
    public var bounds: Bounds2
    /// Format 2: decks, piers, walls and portals. Empty when absent (format 1); omitted from the JSON when empty.
    public var structures: StructureData
    /// Format 2: free-standing barrier lines. Empty when absent; omitted from the JSON when empty.
    public var barriers: [BarrierData]
    /// Format 2: ground height grid. Nil = flat ground at y 0 (format 1 behaviour).
    public var terrain: TerrainData?

    public init(formatVersion: Int = RouteSectionData.currentFormatVersion, section: SectionID, route: RouteID,
                name: String, origin: GeoPoint, originOffset: Vec3, provenance: Provenance, roads: [RoadData],
                junctions: [JunctionData], routePath: RoutePathData, signals: [SignalData], cameras: [CameraData],
                signs: [SignData], markings: [MarkingData], buildings: [BuildingData], shopSlots: [ShopSlotData],
                coverZones: [CoverZoneData], props: [PropData], areas: [AreaData], bounds: Bounds2,
                structures: StructureData = .empty, barriers: [BarrierData] = [], terrain: TerrainData? = nil) {
        self.formatVersion = formatVersion; self.section = section; self.route = route; self.name = name
        self.origin = origin; self.originOffset = originOffset; self.provenance = provenance; self.roads = roads
        self.junctions = junctions; self.routePath = routePath; self.signals = signals; self.cameras = cameras
        self.signs = signs; self.markings = markings; self.buildings = buildings; self.shopSlots = shopSlots
        self.coverZones = coverZones; self.props = props; self.areas = areas; self.bounds = bounds
        self.structures = structures; self.barriers = barriers; self.terrain = terrain
    }

    private enum CodingKeys: String, CodingKey {
        case formatVersion, section, route, name, origin, originOffset, provenance, roads, junctions, routePath, signals
        case cameras, signs, markings, buildings, shopSlots, coverZones, props, areas, bounds, structures, barriers, terrain
    }

    /// Format 1 keys are required as before; format 2 keys are optional.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(formatVersion: try c.decode(Int.self, forKey: .formatVersion),
                  section: try c.decode(SectionID.self, forKey: .section), route: try c.decode(RouteID.self, forKey: .route),
                  name: try c.decode(String.self, forKey: .name), origin: try c.decode(GeoPoint.self, forKey: .origin),
                  originOffset: try c.decode(Vec3.self, forKey: .originOffset),
                  provenance: try c.decode(Provenance.self, forKey: .provenance),
                  roads: try c.decode([RoadData].self, forKey: .roads),
                  junctions: try c.decode([JunctionData].self, forKey: .junctions),
                  routePath: try c.decode(RoutePathData.self, forKey: .routePath),
                  signals: try c.decode([SignalData].self, forKey: .signals),
                  cameras: try c.decode([CameraData].self, forKey: .cameras),
                  signs: try c.decode([SignData].self, forKey: .signs),
                  markings: try c.decode([MarkingData].self, forKey: .markings),
                  buildings: try c.decode([BuildingData].self, forKey: .buildings),
                  shopSlots: try c.decode([ShopSlotData].self, forKey: .shopSlots),
                  coverZones: try c.decode([CoverZoneData].self, forKey: .coverZones),
                  props: try c.decode([PropData].self, forKey: .props), areas: try c.decode([AreaData].self, forKey: .areas),
                  bounds: try c.decode(Bounds2.self, forKey: .bounds),
                  structures: try c.decodeIfPresent(StructureData.self, forKey: .structures) ?? .empty,
                  barriers: try c.decodeIfPresent([BarrierData].self, forKey: .barriers) ?? [],
                  terrain: try c.decodeIfPresent(TerrainData.self, forKey: .terrain))
    }

    /// Format 2 keys are written only when they carry data, so a file without them stays byte-identical.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(formatVersion, forKey: .formatVersion); try c.encode(section, forKey: .section)
        try c.encode(route, forKey: .route); try c.encode(name, forKey: .name); try c.encode(origin, forKey: .origin)
        try c.encode(originOffset, forKey: .originOffset); try c.encode(provenance, forKey: .provenance)
        try c.encode(roads, forKey: .roads); try c.encode(junctions, forKey: .junctions)
        try c.encode(routePath, forKey: .routePath); try c.encode(signals, forKey: .signals)
        try c.encode(cameras, forKey: .cameras); try c.encode(signs, forKey: .signs); try c.encode(markings, forKey: .markings)
        try c.encode(buildings, forKey: .buildings); try c.encode(shopSlots, forKey: .shopSlots)
        try c.encode(coverZones, forKey: .coverZones); try c.encode(props, forKey: .props); try c.encode(areas, forKey: .areas)
        try c.encode(bounds, forKey: .bounds)
        if !structures.isEmpty { try c.encode(structures, forKey: .structures) }
        if !barriers.isEmpty { try c.encode(barriers, forKey: .barriers) }
        try c.encodeIfPresent(terrain, forKey: .terrain)
    }
}

/// Where the data came from. Feeds the credits screen and `docs/CREDITS.md`.
public struct Provenance: Hashable, Codable, Sendable {
    /// Credit lines shown on the splash and in Settings > About > Data licences, each exactly as
    /// docs/SECURITY.md rule 5 words it. For OSM data that is `Provenance.osmAttribution`.
    public var attributions: [String]
    /// OSM extract date (yyyy-MM-dd) the file was built from. Not a build timestamp (keeps output stable).
    public var osmExtractDate: String
    /// Pipeline version that wrote the file.
    public var pipelineVersion: String
    /// True only when the map-data verification task has checked the section against OSM.
    public var verified: Bool
    public init(attributions: [String], osmExtractDate: String, pipelineVersion: String, verified: Bool) {
        self.attributions = attributions; self.osmExtractDate = osmExtractDate
        self.pipelineVersion = pipelineVersion; self.verified = verified
    }

    /// The OpenStreetMap credit, word for word as docs/SECURITY.md rule 5 requires. The map pipeline writes
    /// this constant (never its own copy) into every route file; tests compare against it.
    public static let osmAttribution = "Map data © OpenStreetMap contributors (ODbL), openstreetmap.org/copyright"
}

/// Reference back to source data for verification (never shipped as a name).
public struct SourceRef: Hashable, Codable, Sendable {
    public enum Kind: String, Hashable, Codable, Sendable { case osmNode, osmWay, osmRelation, levelData, design, tflLayer }
    public var kind: Kind
    /// OSM numeric id, level-data id or TfL feature id, as text.
    public var id: String
    public init(kind: Kind, id: String) { self.kind = kind; self.id = id }
}

public struct Bounds2: Hashable, Codable, Sendable {
    public var min: Vec2
    public var max: Vec2
    public init(min: Vec2, max: Vec2) { self.min = min; self.max = max }
}

public enum RoadClass: String, Hashable, Codable, Sendable {
    case motorway, trunk, primary, secondary, tertiary, residential, service, slip
}

public enum RoadRole: String, Hashable, Codable, Sendable {
    /// The carriageway the run follows.
    case route
    /// The other carriageway of the same road: scenery with traffic, drivable but off-route.
    case opposing
    /// Slips and side roads leaving the route: drivable for `drivableLengthMetres`, then blocked (R-SIDE-1).
    case sideRoad
    /// Roundabout rings and junction connectors.
    case junction
    /// Visible but never drivable (beyond side-road blocks, roads in the distance).
    case scenery
}

/// One directed road piece. Two-way roads are two `RoadData`s (one per direction) sharing a centre line.
public struct RoadData: Hashable, Codable, Sendable {
    public var id: RoadID
    public var roadClass: RoadClass
    public var role: RoadRole
    /// Road number or street name for signs ("A406", "North Circular Road"). Never a business name: the
    /// pipeline drops names on service roads, car parks and private ways.
    public var ref: String?
    /// Centre line of the whole carriageway in travel direction, metres. `y` is the road surface height
    /// (flyovers and underpasses are real 3D).
    public var centreline: [Vec3]
    /// Left to right in travel direction (lane 0 = UK slow lane).
    public var lanes: [LaneData]
    /// Limits along the road; spans cover the full length, in order.
    public var speedLimits: [LimitSpan]
    /// Drivable length from the road start. Nil = fully drivable. Side roads: the 200 m rule result.
    public var drivableLengthMetres: Double?
    /// Natural block placed at `drivableLengthMetres` (`world.json: sideRoads.blockKinds`).
    public var blockKind: String?
    public var isBusRoute: Bool
    /// OSM `layer`/bridge/tunnel, used by GameWorld for decks and by LOS.
    public var structure: Structure
    public var kerbs: KerbSides
    public var source: [SourceRef]
    /// Extra surface at the road start after a lane drop (D-A19). Nil (and absent from the JSON) for every other
    /// road. Read the edges with `drivableEdges(atDistance:)`, never by summing lanes.
    public var startTaper: StartTaper?
    /// Format 2: what lies beyond the lanes on each side (shoulder, kerb, verge, barrier). Nil = unknown (format 1):
    /// physics keeps "outside the lanes is a wall" and `kerbs`. Read with `edgeLines(atDistance:)`.
    public var edges: EdgeProfile?
    /// Format 2: the other carriageway of a dual carriageway (same `ref`, opposite direction), if paired.
    public var pairedRoad: RoadID?
    /// Format 2: width of the central reservation between this carriageway's right lane edge and the paired
    /// carriageway's, metres. Nil when not paired.
    public var reservationWidthMetres: Double?

    public enum Structure: String, Hashable, Codable, Sendable { case ground, bridge, tunnel, underpass }
    public struct KerbSides: Hashable, Codable, Sendable {
        /// Invisible barrier on the kerb line (`world.json: kerbs`), left and right of travel.
        public var left: Bool
        public var right: Bool
        public init(left: Bool, right: Bool) { self.left = left; self.right = right }
    }

    public init(id: RoadID, roadClass: RoadClass, role: RoadRole, ref: String?, centreline: [Vec3], lanes: [LaneData],
                speedLimits: [LimitSpan], drivableLengthMetres: Double?, blockKind: String?, isBusRoute: Bool,
                structure: Structure, kerbs: KerbSides, source: [SourceRef], startTaper: StartTaper? = nil,
                edges: EdgeProfile? = nil, pairedRoad: RoadID? = nil, reservationWidthMetres: Double? = nil) {
        self.id = id; self.roadClass = roadClass; self.role = role; self.ref = ref; self.centreline = centreline
        self.lanes = lanes; self.speedLimits = speedLimits; self.drivableLengthMetres = drivableLengthMetres
        self.blockKind = blockKind; self.isBusRoute = isBusRoute; self.structure = structure; self.kerbs = kerbs
        self.source = source; self.startTaper = startTaper; self.edges = edges; self.pairedRoad = pairedRoad
        self.reservationWidthMetres = reservationWidthMetres
    }

    /// Same as the synthesised decoder, plus: a taper longer than the drivable road is refused.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(id: try c.decode(RoadID.self, forKey: .id), roadClass: try c.decode(RoadClass.self, forKey: .roadClass),
                  role: try c.decode(RoadRole.self, forKey: .role), ref: try c.decodeIfPresent(String.self, forKey: .ref),
                  centreline: try c.decode([Vec3].self, forKey: .centreline), lanes: try c.decode([LaneData].self, forKey: .lanes),
                  speedLimits: try c.decode([LimitSpan].self, forKey: .speedLimits),
                  drivableLengthMetres: try c.decodeIfPresent(Double.self, forKey: .drivableLengthMetres),
                  blockKind: try c.decodeIfPresent(String.self, forKey: .blockKind),
                  isBusRoute: try c.decode(Bool.self, forKey: .isBusRoute),
                  structure: try c.decode(Structure.self, forKey: .structure), kerbs: try c.decode(KerbSides.self, forKey: .kerbs),
                  source: try c.decode([SourceRef].self, forKey: .source),
                  startTaper: try c.decodeIfPresent(StartTaper.self, forKey: .startTaper),
                  edges: try c.decodeIfPresent(EdgeProfile.self, forKey: .edges),
                  pairedRoad: try c.decodeIfPresent(RoadID.self, forKey: .pairedRoad),
                  reservationWidthMetres: try c.decodeIfPresent(Double.self, forKey: .reservationWidthMetres))
        guard startTaperFits else {
            throw DecodingError.dataCorruptedError(forKey: .startTaper, in: c, debugDescription: "Start taper is longer than the road")
        }
        if let width = reservationWidthMetres, !(width.isFinite && width >= 0) {
            throw DecodingError.dataCorruptedError(forKey: .reservationWidthMetres, in: c,
                                                   debugDescription: "Reservation width must be finite and not negative")
        }
    }
}

public enum LaneKind: String, Hashable, Codable, Sendable { case general, bus, turnLeft, turnRight, hardShoulder, slipMerge }

public struct LaneData: Hashable, Codable, Sendable {
    public var kind: LaneKind
    public var widthMetres: Double
    /// Bus lane operating hours, e.g. "Mo-Sa 07:00-19:00" (OSM `bus:lanes:conditional` or TfL layer);
    /// nil = `enforcement.json: busLane.defaultOperatingHours`.
    public var busHours: String?
    /// Lane-line style on this lane's right edge: "dashed", "solid", "none", "hatched".
    public var rightLine: String
    public init(kind: LaneKind, widthMetres: Double, busHours: String?, rightLine: String) {
        self.kind = kind; self.widthMetres = widthMetres; self.busHours = busHours; self.rightLine = rightLine
    }
}

public struct LimitSpan: Hashable, Codable, Sendable {
    public var fromMetres: Double
    public var toMetres: Double
    public var mph: Int
    public var verified: Bool
    public init(fromMetres: Double, toMetres: Double, mph: Int, verified: Bool) {
        self.fromMetres = fromMetres; self.toMetres = toMetres; self.mph = mph; self.verified = verified
    }
}

public struct JunctionData: Hashable, Codable, Sendable {
    public enum Kind: String, Hashable, Codable, Sendable { case roundabout, signalised, merge, diverge, priority, interchange }
    public var id: JunctionID
    public var kind: Kind
    public var position: Vec3
    /// Lane-level connectivity through the junction.
    public var links: [LaneLink]
    public var signal: SignalID?
    /// Format 2: the junction's paved area as one polygon with islands. Nil = not built (format 1, or a junction
    /// the pipeline could not outline); GameWorld then falls back to overlapping ribbons.
    public var surface: JunctionSurface?
    public init(id: JunctionID, kind: Kind, position: Vec3, links: [LaneLink], signal: SignalID?,
                surface: JunctionSurface? = nil) {
        self.id = id; self.kind = kind; self.position = position; self.links = links; self.signal = signal
        self.surface = surface
    }
}

public struct LaneLink: Hashable, Codable, Sendable {
    public var from: LaneRef
    public var to: LaneRef
    public init(from: LaneRef, to: LaneRef) { self.from = from; self.to = to }
}

public struct RoutePathData: Hashable, Codable, Sendable {
    /// Route-carriageway roads in driving order.
    public var roads: [RoadID]
    /// Start pose (player spawn) and start line.
    public var start: Pose
    public var startLine: LineSegment
    public var finishLine: LineSegment
    /// Split checkpoints (v1), metres along the route.
    public var checkpointsMetres: [Double]
    public var lengthMetres: Double
    public init(roads: [RoadID], start: Pose, startLine: LineSegment, finishLine: LineSegment,
                checkpointsMetres: [Double], lengthMetres: Double) {
        self.roads = roads; self.start = start; self.startLine = startLine; self.finishLine = finishLine
        self.checkpointsMetres = checkpointsMetres; self.lengthMetres = lengthMetres
    }
}

public struct LineSegment: Hashable, Codable, Sendable {
    public var a: Vec3
    public var b: Vec3
    public init(a: Vec3, b: Vec3) { self.a = a; self.b = b }
}

public struct SignalData: Hashable, Codable, Sendable {
    public var id: SignalID
    /// Stop lines this signal controls (one per approach lane group).
    public var stopLines: [StopLine]
    /// Fixed plan (`enforcement.json: signals`); per-run offset drawn from the `.signals` stream.
    public var cycleSeconds: Double
    public var greenSeconds: Double
    public var source: [SourceRef]
    public struct StopLine: Hashable, Codable, Sendable {
        public var road: RoadID
        public var distance: Double
        public var line: LineSegment
        public init(road: RoadID, distance: Double, line: LineSegment) { self.road = road; self.distance = distance; self.line = line }
    }
    public init(id: SignalID, stopLines: [StopLine], cycleSeconds: Double, greenSeconds: Double, source: [SourceRef]) {
        self.id = id; self.stopLines = stopLines; self.cycleSeconds = cycleSeconds; self.greenSeconds = greenSeconds; self.source = source
    }
}

public enum CameraType: String, Hashable, Codable, Sendable {
    case fixedSpeed, averageSpeed, redLight, busLane, boxJunction, mobileVan

    /// Maps a `data/levels` camera `type` to the runtime type. Level files call the van `mobileSpeed`
    /// (docs/SECURITY.md rule 8 wording); at runtime it is `mobileVan`. Every other level type is the raw value.
    public init?(levelType: String) {
        if levelType == "mobileSpeed" { self = .mobileVan } else { self.init(rawValue: levelType) }
    }

    /// Decodes the runtime names and the level-file alias `mobileSpeed`; always encodes the runtime name.
    public init(from decoder: any Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        guard let type = CameraType(levelType: raw) else {
            throw DecodingError.dataCorrupted(.init(codingPath: decoder.codingPath,
                                                    debugDescription: "Unknown camera type \(raw)"))
        }
        self = type
    }
}

/// An enforcement camera (GDD 4.6). Matches `data/levels` camera records.
public struct CameraData: Hashable, Codable, Sendable {
    public enum Origin: String, Hashable, Codable, Sendable { case osm, design }
    public var id: CameraID
    public var type: CameraType
    /// `osm` = real position from OSM; `design` = placed at a real anchor feature, illustrative.
    public var origin: Origin
    public var illustrative: Bool
    /// Camera head/pole position.
    public var position: Vec3
    /// Road (carriageway) this camera enforces; `facingVerified` false = assumed route direction.
    public var enforcesRoad: RoadID
    public var facingVerified: Bool
    /// Trigger line across all lanes of `enforcesRoad` (fixed speed, red light) or entry gantry (average).
    public var triggerLine: LineSegment
    public var triggerDistance: Double
    /// Average-speed exit gantry; nil for other types.
    public var exitLine: LineSegment?
    public var exitDistance: Double?
    public var limitMph: Int
    /// Signal / bus lane / yellow box this camera watches (design cameras).
    public var anchor: SourceRef?
    public var source: [SourceRef]
    /// Where a mobile van parks (`mobileVanCandidates[].placement` in the level file). Nil for every other type.
    public var placement: VanPlacement?

    /// Mobile-van parking spot kinds (GDD 4.6.1). Never on a pole, gantry or fixed housing (SECURITY rule 8).
    public enum VanPlacement: String, Hashable, Codable, Sendable {
        /// On the verge beside the carriageway.
        case verge
        /// In the mouth of a side road, facing the route.
        case sideRoadMouth
    }

    public init(id: CameraID, type: CameraType, origin: Origin, illustrative: Bool, position: Vec3, enforcesRoad: RoadID,
                facingVerified: Bool, triggerLine: LineSegment, triggerDistance: Double, exitLine: LineSegment?,
                exitDistance: Double?, limitMph: Int, anchor: SourceRef?, source: [SourceRef],
                placement: VanPlacement? = nil) {
        self.id = id; self.type = type; self.origin = origin; self.illustrative = illustrative; self.position = position
        self.enforcesRoad = enforcesRoad; self.facingVerified = facingVerified; self.triggerLine = triggerLine
        self.triggerDistance = triggerDistance; self.exitLine = exitLine; self.exitDistance = exitDistance
        self.limitMph = limitMph; self.anchor = anchor; self.source = source; self.placement = placement
    }
}

/// A road sign. Text is limited to road numbers, place names and limits (UK sign faces, OGL).
public struct SignData: Hashable, Codable, Sendable {
    public enum Kind: String, Hashable, Codable, Sendable {
        case speedLimit, cameraWarning, direction, motorwayDirection, roundabout, noEntry, roadworks, roadClosed, giveWay, other
    }
    public var kind: Kind
    public var pose: Pose
    /// Free text for direction signs ("A406 Edmonton (A10)"); nil for symbol signs.
    public var text: String?
    public var value: Int?
    public var source: [SourceRef]
    public init(kind: Kind, pose: Pose, text: String?, value: Int?, source: [SourceRef]) {
        self.kind = kind; self.pose = pose; self.text = text; self.value = value; self.source = source
    }
}

public struct MarkingData: Hashable, Codable, Sendable {
    /// Format 2 adds `chevrons` (merge/diverge gores) and `edgeLine` (solid edge lines the pipeline cannot
    /// express as `EdgeSide.edgeLine`, e.g. around junction surfaces). Readers ignore kinds they do not draw.
    public enum Kind: String, Hashable, Codable, Sendable {
        case yellowBox, hatching, busLaneText, keepClear, arrow, stopLine, giveWayLine
        case chevrons, edgeLine
    }
    public var kind: Kind
    /// Polygon outline on the road surface (plan view, y = surface height).
    public var outline: [Vec3]
    public var source: [SourceRef]
    public init(kind: Kind, outline: [Vec3], source: [SourceRef]) { self.kind = kind; self.outline = outline; self.source = source }
}

public struct BuildingData: Hashable, Codable, Sendable {
    public var id: BuildingID
    /// Plan-view footprint, counter-clockwise from above, metres.
    public var footprint: [Vec2]
    public var baseHeight: Double
    public var heightMetres: Double
    /// From OSM `roof:shape` where tagged: "flat", "gabled", "hipped".
    public var roof: String
    /// Coarse colour family for procedural facades, e.g. "brick", "render", "glass", "shed".
    public var facade: String
    public var shopSlot: ShopSlotID?
    public var source: [SourceRef]
    public init(id: BuildingID, footprint: [Vec2], baseHeight: Double, heightMetres: Double, roof: String, facade: String,
                shopSlot: ShopSlotID?, source: [SourceRef]) {
        self.id = id; self.footprint = footprint; self.baseHeight = baseHeight; self.heightMetres = heightMetres
        self.roof = roof; self.facade = facade; self.shopSlot = shopSlot; self.source = source
    }
}

/// A shop on the route. Name and logo come from the spin-off catalogue only when approved; until then
/// GameWorld shows an unbranded fascia.
public struct ShopSlotData: Hashable, Codable, Sendable {
    public var id: ShopSlotID
    public var spinOff: SpinOffID
    /// Shop category ("supermarket", "petrol station"), never a name.
    public var category: String
    public var frontage: LineSegment
    public var building: BuildingID?
    public init(id: ShopSlotID, spinOff: SpinOffID, category: String, frontage: LineSegment, building: BuildingID?) {
        self.id = id; self.spinOff = spinOff; self.category = category; self.frontage = frontage; self.building = building
    }
}

public struct CoverZoneData: Hashable, Codable, Sendable {
    public enum Kind: String, Hashable, Codable, Sendable { case flyover, bridge, underpass, tunnel }
    public var kind: Kind
    public var outline: [Vec2]
    /// Height of the cover's underside.
    public var clearanceHeight: Double
    public var deckHeight: Double
    public init(kind: Kind, outline: [Vec2], clearanceHeight: Double, deckHeight: Double) {
        self.kind = kind; self.outline = outline; self.clearanceHeight = clearanceHeight; self.deckHeight = deckHeight
    }
}

public struct PropData: Hashable, Codable, Sendable {
    /// Prop kind key, e.g. "barrier.armco", "block.roadworks", "streetlight", "tree", "busStop".
    /// GameWorld maps kinds to meshes and instances repeated kinds.
    public var kind: String
    public var pose: Pose
    /// True if cars collide with it (GameCore treats it as a barrier).
    public var solid: Bool
    public var size: Vec3
    public init(kind: String, pose: Pose, solid: Bool, size: Vec3) { self.kind = kind; self.pose = pose; self.solid = solid; self.size = size }
}

public struct AreaData: Hashable, Codable, Sendable {
    /// "grass", "park", "carPark", "pavement", "water", "verge", "railway".
    public var kind: String
    public var outline: [Vec2]
    public init(kind: String, outline: [Vec2]) { self.kind = kind; self.outline = outline }
}

/// Optional TfL open-data layer, kept in its own file `data/routes/<sectionId>.tfl.<layer>.json` and never
/// merged into OSM features (docs/SECURITY.md rule 4, R-13). Deleting the file removes the layer.
public struct TflLayerData: Hashable, Codable, Sendable {
    public enum Layer: String, Hashable, Codable, Sendable { case busLanes, trafficSignals, yellowBoxes }
    public var formatVersion: Int
    public var section: SectionID
    public var layer: Layer
    /// Exact attribution lines from docs/SECURITY.md rule 5.
    public var attributions: [String]
    public var extractDate: String
    public var features: [Feature]
    public struct Feature: Hashable, Codable, Sendable {
        public var id: String
        public var outline: [Vec3]
        public var hours: String?
        public init(id: String, outline: [Vec3], hours: String?) { self.id = id; self.outline = outline; self.hours = hours }
    }
    public init(formatVersion: Int = RouteSectionData.currentFormatVersion, section: SectionID, layer: Layer,
                attributions: [String], extractDate: String, features: [Feature]) {
        self.formatVersion = formatVersion; self.section = section; self.layer = layer
        self.attributions = attributions; self.extractDate = extractDate; self.features = features
    }
}
