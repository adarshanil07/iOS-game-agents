// Owner: gameplay-engineer (T-022). A small hand-built section with known geometry, for exact assertions.
import CoreContracts
import Foundation

/// Layout (metres, north = -Z):
///  - `A` route: (0,0)->(0,-500), 3 lanes of 3.65 m, 30 mph to 200 m then 50 mph.
///  - `B` route: (0,-500)->(600,-500), 2 lanes of 3.5 m, 40 mph, signal stop line at 20 m. Flyover slab over x 250...350.
///  - `S` side road: (0,-300)->(-300,-300), 1 lane, drivable 200 m then blocked.
///  - `O` opposing carriageway of A: (12,-500)->(12,0), 2 lanes.
///  - Building x 200...240, z -560...-520, 10 m high.
enum SyntheticRoute {
    static func limit(_ to: Double, _ mph: Int, from: Double = 0) -> LimitSpan { LimitSpan(fromMetres: from, toMetres: to, mph: mph, verified: true) }

    static func road(_ id: String, role: RoadRole, _ pts: [Vec3], lanes: Int, width: Double, limits: [LimitSpan],
                     drivable: Double? = nil) -> RoadData {
        RoadData(id: RoadID(id), roadClass: .trunk, role: role, ref: nil, centreline: pts,
                 lanes: Array(repeating: LaneData(kind: .general, widthMetres: width, busHours: nil, rightLine: "dashed"), count: lanes),
                 speedLimits: limits, drivableLengthMetres: drivable, blockKind: drivable == nil ? nil : "barrier", isBusRoute: false,
                 structure: .ground, kerbs: .init(left: true, right: true), source: [])
    }

    static func section(name: String = "syn1", offset: Vec3 = .zero, routeRoads: [String] = ["A", "B"]) -> RouteSectionData {
        let a = road("A", role: .route, [Vec3(0, 0, 0), Vec3(0, 0, -500)], lanes: 3, width: 3.65, limits: [limit(200, 30), limit(500, 50, from: 200)])
        let b = road("B", role: .route, [Vec3(0, 0, -500), Vec3(600, 0, -500)], lanes: 2, width: 3.5, limits: [limit(600, 40)])
        let s = road("S", role: .sideRoad, [Vec3(0, 0, -300), Vec3(-300, 0, -300)], lanes: 1, width: 3.5, limits: [limit(300, 30)], drivable: 200)
        let o = road("O", role: .opposing, [Vec3(12, 0, -500), Vec3(12, 0, 0)], lanes: 2, width: 3.5, limits: [limit(500, 50)])
        let links = [LaneLink(from: LaneRef(road: "A", lane: 0), to: LaneRef(road: "B", lane: 0)),
                     LaneLink(from: LaneRef(road: "A", lane: 1), to: LaneRef(road: "B", lane: 1)),
                     LaneLink(from: LaneRef(road: "A", lane: 2), to: LaneRef(road: "B", lane: 1)),
                     LaneLink(from: LaneRef(road: "S", lane: 0), to: LaneRef(road: "A", lane: 0))]
        let junction = JunctionData(id: "jn1", kind: .merge, position: Vec3(0, 0, -500), links: links, signal: nil)
        let signal = SignalData(id: "sg1", stopLines: [.init(road: "B", distance: 20, line: LineSegment(a: Vec3(20, 0, -497), b: Vec3(20, 0, -503)))],
                                cycleSeconds: 50, greenSeconds: 20, source: [])
        let camera = CameraData(id: "cam1", type: .fixedSpeed, origin: .design, illustrative: true, position: Vec3(5, 4, -250), enforcesRoad: "A",
                                facingVerified: false, triggerLine: LineSegment(a: Vec3(-5, 0, -250), b: Vec3(5, 0, -250)), triggerDistance: 250,
                                exitLine: nil, exitDistance: nil, limitMph: 30, anchor: nil, source: [])
        let building = BuildingData(id: "bd1", footprint: [Vec2(200, -560), Vec2(240, -560), Vec2(240, -520), Vec2(200, -520)],
                                    baseHeight: 0, heightMetres: 10, roof: "flat", facade: "brick", shopSlot: nil, source: [])
        let flyover = CoverZoneData(kind: .flyover, outline: [Vec2(250, -520), Vec2(350, -520), Vec2(350, -480), Vec2(250, -480)],
                                    clearanceHeight: 5.5, deckHeight: 7)
        return RouteSectionData(section: SectionID(name), route: "syn", name: "Synthetic", origin: GeoPoint(lat: 51.6, lon: -0.03),
                                originOffset: offset, provenance: Provenance(attributions: [], osmExtractDate: "2026-12-01", pipelineVersion: "t", verified: false),
                                roads: [a, b, s, o], junctions: [junction],
                                routePath: RoutePathData(roads: routeRoads.map { RoadID($0) }, start: Pose(position: Vec3(0, 0, 0), yaw: 0),
                                                         startLine: LineSegment(a: Vec3(-5.5, 0, 0), b: Vec3(5.5, 0, 0)),
                                                         finishLine: LineSegment(a: Vec3(600, 0, -495), b: Vec3(600, 0, -505)),
                                                         checkpointsMetres: [], lengthMetres: 1100),
                                signals: [signal], cameras: [camera], signs: [], markings: [], buildings: [building], shopSlots: [],
                                coverZones: [flyover], props: [], areas: [], bounds: Bounds2(min: Vec2(-300, -600), max: Vec2(600, 10)))
    }
}
