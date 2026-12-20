// Owner: map-data task (gameplay-engineer). Tests the route builder on a small invented map (no network, no cache)
// and checks the committed r1s1 file. All names here are made up.
import CoreContracts
import Foundation
import Testing
@testable import MapPipelineCore

/// A tiny invented OSM extract: a westbound dual carriageway "A999" with side roads, a slip, a flyover, a shop.
enum Fixture {
    static let origin = GeoPoint(lat: 51.6, lon: 0.0)
    static let projection = LocalProjection(origin: origin)

    struct Builder {
        var elements: [String] = []
        var nextNode: Int64 = 1000
        var nextWay: Int64 = 500

        /// Adds a way through metre points (x east, z south); returns its id and node ids.
        mutating func way(_ pts: [(Double, Double)], tags: [String: String], nodeIDs: [Int64]? = nil) -> (id: Int64, nodes: [Int64]) {
            let id = nextWay; nextWay += 1
            let nodes = nodeIDs ?? pts.map { _ in defer { nextNode += 1 }; return nextNode }
            let geo = pts.map { p -> String in
                let g = Fixture.projection.unproject(Vec3(p.0, 0, p.1))
                return "{\"lat\":\(g.lat),\"lon\":\(g.lon)}"
            }
            let t = tags.sorted { $0.key < $1.key }.map { "\"\($0.key)\":\"\($0.value)\"" }.joined(separator: ",")
            elements.append("{\"type\":\"way\",\"id\":\(id),\"nodes\":[\(nodes.map(String.init).joined(separator: ","))],\"geometry\":[\(geo.joined(separator: ","))],\"tags\":{\(t)}}")
            return (id, nodes)
        }

        mutating func node(_ p: (Double, Double), tags: [String: String]) -> Int64 {
            let id = nextNode; nextNode += 1
            let g = Fixture.projection.unproject(Vec3(p.0, 0, p.1))
            let t = tags.sorted { $0.key < $1.key }.map { "\"\($0.key)\":\"\($0.value)\"" }.joined(separator: ",")
            elements.append("{\"type\":\"node\",\"id\":\(id),\"lat\":\(g.lat),\"lon\":\(g.lon),\"tags\":{\(t)}}")
            return id
        }

        var json: Data {
            Data("{\"osm3s\":{\"timestamp_osm_base\":\"2026-01-02T03:04:05Z\"},\"elements\":[\(elements.joined(separator: ","))]}".utf8)
        }
    }

    static func osm() throws -> OSMData { try OSMData(json: osmJSON()) }

    static func osmJSON() -> Data {
        var b = Builder()
        let line = stride(from: 0.0, through: 2000, by: 100).map { (-$0, 0.0) }
        let trunk = b.way(line, tags: ["highway": "trunk", "ref": "A999", "name": "Test Road", "oneway": "yes", "lanes": "2", "maxspeed": "50 mph"])
        _ = b.way(line.reversed().map { ($0.0, -15.0) }, tags: ["highway": "trunk", "ref": "A999", "oneway": "yes", "lanes": "2", "maxspeed": "50 mph"])
        func node(at x: Double) -> Int64 { trunk.nodes[Int(-x / 100)] }
        // 1. Long side road south of the route: must be cut at 200 m.
        _ = b.way([(-500, 0)] + (1...6).map { (-500, Double($0) * 100) }, tags: ["highway": "residential"], nodeIDs: [node(at: -500)] + (0..<6).map { _ in defer { b.nextNode += 1 }; return b.nextNode })
        // 2. Side road with a T junction 80 m out: cut before the junction.
        let tNode = b.nextNode; b.nextNode += 1
        _ = b.way([(-1000, 0), (-1000, -40), (-1000, -80)], tags: ["highway": "residential"], nodeIDs: [node(at: -1000), b.nextNode, tNode]); b.nextNode += 1
        _ = b.way([(-1000, -80), (-1300, -80)], tags: ["highway": "residential"], nodeIDs: [tNode, b.nextNode]); b.nextNode += 1
        _ = b.way([(-1000, -80), (-700, -80)], tags: ["highway": "residential"], nodeIDs: [tNode, b.nextNode]); b.nextNode += 1
        // 3. Dead end 100 m long.
        _ = b.way([(-1500, 0), (-1500, 50), (-1500, 100)], tags: ["highway": "residential"], nodeIDs: [node(at: -1500), b.nextNode, b.nextNode + 1]); b.nextNode += 2
        // 4. A slip that leaves the route and runs 500 m.
        _ = b.way([(-1200, 0), (-1250, 100), (-1300, 300), (-1350, 500)], tags: ["highway": "primary_link", "oneway": "yes", "lanes": "1"],
                  nodeIDs: [node(at: -1200), b.nextNode, b.nextNode + 1, b.nextNode + 2]); b.nextNode += 3
        // A flyover crossing the route at x = -300 (own nodes, layer 1).
        _ = b.way([(-300, -200), (-300, -100), (-300, 0), (-300, 100), (-300, 200)], tags: ["highway": "motorway", "ref": "M9", "oneway": "yes", "bridge": "yes", "layer": "1", "lanes": "2"])
        // A building beside the route tagged as a shop with a made-up name, plus a camera and a signal.
        _ = b.way([(-800, 40), (-780, 40), (-780, 60), (-800, 60), (-800, 40)],
                  tags: ["building": "retail", "building:levels": "3", "shop": "supermarket", "name": "Acme Mart", "brand": "Acme"])
        _ = b.node((-900, 0), tags: ["highway": "speed_camera", "maxspeed": "50 mph"])
        _ = b.node((-1400, 0), tags: ["highway": "traffic_signals"])
        return b.json
    }

    static func x(_ metres: Double, _ z: Double = 0) -> (lat: Double, lon: Double) {
        let g = projection.unproject(Vec3(metres, 0, z)); return (g.lat, g.lon)
    }

    static let route1Camera = camera(id: "tsec_cam1", at: x(-900), extra: "")
    static func camera(id: String, at p: (lat: Double, lon: Double), extra: String) -> String {
        """
        {"id":"\(id)","type":"fixedSpeed","source":"osm","illustrative":false,"scope":"slice","osmNode":1,
         "lat":\(p.lat),"lon":\(p.lon),"limitMph":50,"facing":"unknown","verified":false\(extra)}
        """
    }

    static func sectionJSON(cameras: [String], vans: String = "[]", finishX: Double = -1800) -> String {
        let fin = x(finishX), shop = x(-790, 50)
        return """
        {"id":"tsec","name":"Test section","scope":"slice","lanesVerified":false,"trafficSeed":1,
         "start":{"lat":\(origin.lat),"lon":\(origin.lon),"verified":false},
         "finish":{"lat":\(fin.lat),"lon":\(fin.lon),"verified":false},
         "boundsLatLon":{"south":51.59,"west":-0.04,"north":51.61,"east":0.01},
         "cameras":[\(cameras.joined(separator: ",")),
                    {"id":"tsec_rl1","type":"redLight","source":"design","illustrative":true,"scope":"v1","verified":false}],
         "mobileVanCandidates":\(vans),
         "shops":[{"slotId":"tsec_shop01","spinOffId":"so_test","type":"supermarket (large)","lat":\(shop.lat),"lon":\(shop.lon)}]}
        """
    }

    static func section(cameras: [String], vans: String = "[]", finishX: Double = -1800) throws -> LevelSection {
        try JSONDecoder().decode(LevelSection.self, from: Data(sectionJSON(cameras: cameras, vans: vans, finishX: finishX).utf8))
    }

    static let level: LevelSection = {
        // swiftlint:disable:next force_try
        try! section(cameras: [route1Camera])
    }()

    static let tuning: BuildTuning = {
        let world = """
        {"defaultLaneWidthMetres":3.65,"laneDropTaperMetres":80,"defaultSlipLaneWidthMetres":3.5,
         "sideRoads":{"drivableLengthMetres":200,"minDrivableLengthMetres":30,"blockKinds":["roadworks","roadClosedBarrier","bollards"],"sceneryBeyondBlockMetres":60}}
        """
        let enforcement = #"{"signals":{"greenSeconds":20,"amberSeconds":3,"redSeconds":25,"redAmberSeconds":2},"mobileVan":{"verge":{"lateralOffsetOutsideEdgeLineMetres":1.5}}}"#
        // swiftlint:disable:next force_try
        return try! BuildTuning(world: Data(world.utf8), enforcement: Data(enforcement.utf8))
    }()

    static func build(level: LevelSection = Fixture.level) throws -> RouteSectionData {
        let banned = try BannedNames(names: ["Acme"])
        return try RouteBuilder.build(BuildInputs(routeID: "t", roadRef: "A999", level: level, osm: osm(), tuning: tuning, banned: banned)).route
    }
}

@Suite("RouteBuilder on an invented map")
struct BuildFixtureTests {
    @Test("the same inputs give byte-identical output")
    func deterministic() throws {
        let a = try RouteWriter.encode(Fixture.build())
        let b = try RouteWriter.encode(Fixture.build())
        #expect(a == b)
        #expect(a.count > 1000)
    }

    @Test("the file decodes with TuningLoader.loadRoute")
    func decodesWithLoader() throws {
        let data = try RouteWriter.encode(Fixture.build())
        let loaded = try TuningLoader(source: .inMemory(["tsec.route.json": data])).loadRoute(SectionID("tsec"))
        #expect(loaded.section == SectionID("tsec"))
        #expect(loaded.routePath.roads.count == 1)
        #expect(abs(loaded.routePath.lengthMetres - 1800) < 5)
    }

    @Test("every side road and slip is cut at 200 m, or before the next junction (min 30 m), with a block kind")
    func sideRoadsAreCut() throws {
        let route = try Fixture.build()
        let side = route.roads.filter { $0.role == .sideRoad }
        #expect(side.count == 4)
        for r in side {
            let drivable = try #require(r.drivableLengthMetres, "side road \(r.id) has no drivable length")
            let total = Polyline(r.centreline).total
            #expect(drivable <= 200.001, "\(r.id) drivable \(drivable)")
            #expect(drivable >= 30 || abs(drivable - total) < 0.02, "\(r.id) drivable \(drivable) of \(total)")
            #expect(r.blockKind != nil, "\(r.id) has no block")
            #expect(["roadworks", "roadClosedBarrier", "bollards"].contains(r.blockKind ?? ""))
        }
        func drivable(_ prefix: String) -> Double? { side.first { $0.source.first?.id == prefix }?.drivableLengthMetres }
        // Way ids follow creation order in the fixture: 502 long road, 503 T road, 506 dead end, 507 slip.
        #expect(abs((drivable("502") ?? 0) - 200) < 0.02)
        let t = try #require(drivable("503"))
        #expect(t > 60 && t < 80, "T-junction road cut at \(t)")
        #expect(abs((drivable("506") ?? 0) - 100) < 0.02)
        #expect(abs((drivable("507") ?? 0) - 200) < 0.02)
        // A block prop sits at every cut.
        #expect(route.props.filter { $0.kind.hasPrefix("block.") }.count == side.count)
    }

    @Test("the route carriageway has lanes, a limit and the level's two points define its length")
    func routeRoad() throws {
        let route = try Fixture.build()
        let road = try #require(route.roads.first { $0.role == .route })
        #expect(road.lanes.count == 2)
        #expect(road.lanes[0].widthMetres == 3.65)
        #expect(road.speedLimits.first?.mph == 50)
        #expect(road.ref == "A999")
        #expect(route.roads.contains { $0.role == .opposing })
    }

    @Test("a finish in the middle of a segment ends the route exactly there, not at a node")
    func midSegmentFinish() throws {
        // Nodes are every 100 m; the finish at 1850 m is half way between the 1800 and 1900 m nodes.
        let route = try Fixture.build(level: Fixture.section(cameras: [Fixture.route1Camera], finishX: -1850))
        #expect(abs(route.routePath.lengthMetres - 1850) < 1)
        let road = try #require(route.roads.first { $0.role == .route })
        #expect(abs(Polyline(road.centreline).total - 1850) < 1)
        let fin = route.routePath.finishLine
        #expect(abs((fin.a.x + fin.b.x) / 2 + 1850) < 1)
    }

    @Test("a finish projecting beyond the end of the route's road by more than 5 m throws")
    func finishPastTheEndThrows() throws {
        // The road ends at 2000 m; a finish at 2100 m clamps to the end 100 m away.
        #expect(throws: PipelineError.build("the route ends 100 m short of the finish point")) {
            try Fixture.build(level: Fixture.section(cameras: [Fixture.route1Camera], finishX: -2100))
        }
    }

    @Test("only slice fixed-speed cameras are built, with origin osm and unverified facing")
    func cameras() throws {
        let route = try Fixture.build()
        #expect(route.cameras.map(\.id.rawValue) == ["tsec_cam1"])
        let cam = try #require(route.cameras.first)
        #expect(cam.origin == .osm)
        #expect(cam.facingVerified == false)
        #expect(cam.limitMph == 50)
        #expect(abs(cam.triggerDistance - 900) < 5)
        #expect(cam.enforcesRoad == route.routePath.roads[0])
    }

    @Test("signals come from OSM signal nodes on the route")
    func signals() throws {
        let route = try Fixture.build()
        let s = try #require(route.signals.first)
        #expect(route.signals.count == 1)
        #expect(s.cycleSeconds == 50 && s.greenSeconds == 20)
        #expect(abs(s.stopLines[0].distance - 1400) < 5)
    }

    @Test("a flyover over the route becomes a cover zone with the deck height")
    func coverZone() throws {
        let route = try Fixture.build()
        let zone = try #require(route.coverZones.first)
        #expect(zone.kind == .flyover)
        #expect(zone.deckHeight == 7)
        #expect(zone.clearanceHeight < zone.deckHeight)
    }

    @Test("shop slots keep only the spin-off id and a category; no OSM shop name reaches the file")
    func shopsHaveNoNames() throws {
        let route = try Fixture.build()
        let slot = try #require(route.shopSlots.first)
        #expect(slot.spinOff == SpinOffID("so_test"))
        #expect(slot.category == "supermarket")
        #expect(slot.building != nil)
        let b = try #require(route.buildings.first { $0.id == slot.building })
        #expect(abs(b.heightMetres - 9.6) < 0.01)   // 3 levels x 3.2 m
        #expect(areaNorthUp(b.footprint) > 0)       // counter-clockwise from above
        #expect(b.shopSlot == slot.id)
        let text = String(decoding: try RouteWriter.encode(route), as: UTF8.self)
        #expect(!text.contains("Acme"))
    }

    @Test("a missing banned list stops the build with the banned-list error (fail closed)")
    func failsClosedWithoutBannedList() throws {
        let repo = try TempRepo.make()
        defer { try? FileManager.default.removeItem(at: repo.root) }
        let missing = repo.root.appending(path: "secrets/none.txt").path(percentEncoded: false)
        #expect(throws: AuditError.bannedListUnreadable(missing)) {
            try Commands.build(repoRoot: repo.root, section: "tsec", bannedPath: missing) { _ in }
        }
        #expect(!FileManager.default.fileExists(atPath: repo.route.path(percentEncoded: false)))
    }
}

@Suite("Committed r1s1 route file")
struct BuildR1S1Tests {
    static let repoRoot = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

    static func load() throws -> RouteSectionData {
        try TuningLoader(source: .directory(repoRoot.appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
    }

    @Test("r1s1.route.json decodes with TuningLoader.loadRoute and is under 4 MB")
    func decodes() throws {
        let route = try Self.load()
        #expect(route.section == SectionID("r1s1"))
        #expect(abs(route.routePath.lengthMetres - 5273) <= 20, "r1s1 length \(route.routePath.lengthMetres)")
        let url = Self.repoRoot.appending(path: "data/routes/r1s1.route.json")
        let size = try #require(try FileManager.default.attributesOfItem(atPath: url.path(percentEncoded: false))[.size] as? Int)
        #expect(size <= RouteWriter.maxBytes)
        #expect(!route.routePath.roads.isEmpty)
    }

    @Test("both r1s1 fixed cameras are OSM-origin and enforce the eastbound carriageway, not the route")
    func cameras() throws {
        let route = try Self.load()
        let fixed = route.cameras.filter { $0.type == .fixedSpeed }
        #expect(fixed.map(\.id.rawValue) == ["r1s1_cam1", "r1s1_cam2"])
        for c in fixed {
            #expect(c.origin == .osm)
            // Both OSM cameras sit on the eastbound carriageway: they never enforce a route road (rule 8, D-P08).
            #expect(!route.routePath.roads.contains(c.enforcesRoad))
            #expect(route.roads.first { $0.id == c.enforcesRoad }?.role == .opposing)
        }
    }

    @Test("the four r1s1 van candidates are carried in level order on the player route")
    func vans() throws {
        let route = try Self.load()
        let vans = route.cameras.filter { $0.type == .mobileVan }
        #expect(vans.map(\.id.rawValue) == ["r1s1_van1", "r1s1_van2", "r1s1_van3", "r1s1_van4"])
        #expect(vans.allSatisfy { route.routePath.roads.contains($0.enforcesRoad) && $0.origin == .design && $0.illustrative })
    }

    @Test("van triggers on the multi-road route sit at their level atM from the start line, on the right road")
    func vanPlacement() throws {
        let route = try Self.load()
        let atM = ["r1s1_van1": 930.0, "r1s1_van2": 2250, "r1s1_van3": 3450, "r1s1_van4": 4962]
        let lengths = Dictionary(uniqueKeysWithValues: route.roads.map { ($0.id, Polyline($0.centreline).total) })
        // The start line lies startAlong metres into the first route road.
        let line = route.routePath.startLine
        let first = try #require(route.roads.first { $0.id == route.routePath.roads[0] })
        let mid = Vec2((line.a.x + line.b.x) / 2, (line.a.z + line.b.z) / 2)
        let startAlong = Polyline(first.centreline).project(mid).along
        #expect(route.routePath.roads.count > 1)
        for van in route.cameras.filter({ $0.type == .mobileVan }) {
            let index = try #require(route.routePath.roads.firstIndex(of: van.enforcesRoad))
            let before = route.routePath.roads[..<index].reduce(0.0) { $0 + (lengths[$1] ?? 0) }
            let want = try #require(atM[van.id.rawValue])
            #expect(abs(before + van.triggerDistance - (want + startAlong)) < 2, "\(van.id) at \(before + van.triggerDistance - startAlong) m, level says \(want)")
        }
        // At least one van sits beyond the first road, so the preceding road lengths matter.
        #expect(route.cameras.filter { $0.type == .mobileVan }.contains { (route.routePath.roads.firstIndex(of: $0.enforcesRoad) ?? 0) > 0 })
    }

    @Test("every r1s1 side road is cut at 200 m or before the next junction (min 30 m) and has a block kind")
    func sideRoads() throws {
        let route = try Self.load()
        let side = route.roads.filter { $0.role == .sideRoad }
        #expect(side.count > 5)
        for r in side {
            let drivable = try #require(r.drivableLengthMetres, "\(r.id)")
            let total = Polyline(r.centreline).total
            #expect(drivable <= 200.01, "\(r.id)")
            #expect(drivable >= 30 || abs(drivable - total) < 0.05, "\(r.id) drivable \(drivable) of \(total)")   // T-051 stubs: drivable == total
            #expect(r.blockKind != nil, "\(r.id)")
        }
    }

    @Test("r1s1 has buildings, shop slots without names, junction links, signals and flyover cover")
    func content() throws {
        let route = try Self.load()
        #expect(route.buildings.count > 100)
        #expect(!route.shopSlots.isEmpty)
        #expect(route.shopSlots.allSatisfy { !$0.spinOff.rawValue.isEmpty && !$0.category.isEmpty })
        #expect(route.junctions.contains { !$0.links.isEmpty })
        #expect(route.coverZones.contains { $0.kind == .flyover })
        #expect(route.provenance.attributions.contains { $0.contains("OpenStreetMap") })
    }
}

@Suite("Height continuity (T-048)")
struct HeightContinuityTests {
    /// A short bridge way (ground to deck, too short to reach full height) joined to a long deck way.
    @Test("a short ramp and the deck way that continues it meet at one height, within the ramp grade")
    func sharedNodeHasOneHeight() throws {
        var b = Fixture.Builder()
        let ground = b.way([(100, 0), (0, 0)], tags: ["highway": "trunk", "oneway": "yes"])
        let ramp = b.way([(0, 0), (-60, 0)], tags: ["highway": "trunk", "oneway": "yes", "bridge": "yes", "layer": "1"],
                         nodeIDs: [ground.nodes[1], b.nextNode]); b.nextNode += 1
        let deck = b.way([(-60, 0), (-160, 0), (-260, 0), (-360, 0)], tags: ["highway": "trunk", "oneway": "yes", "bridge": "yes", "layer": "1"],
                         nodeIDs: [ramp.nodes[1]] + (0..<3).map { _ in defer { b.nextNode += 1 }; return b.nextNode })
        let model = RoadModel(osm: try OSMData(json: b.json), projection: Fixture.projection, banned: try BannedNames(names: ["Acme"]))
        let rampEnd = model.point(ramp.id, 1), deckStart = model.point(deck.id, 0)
        #expect(rampEnd.y == deckStart.y)
        #expect(rampEnd.y > 4 && rampEnd.y < 7)                 // below full deck: 60 m at 8%
        #expect(model.point(deck.id, 3).y == 7)                  // the deck still reaches full height
        for w in [ground.id, ramp.id, deck.id] {
            let h = model.wayHeights[w] ?? []
            #expect(zip(h, h.dropFirst()).allSatisfy { abs($1 - $0) <= 0.08 * 100.01 })
        }
    }

    @Test("the smoother levels the shipped file's linked ends and changes nothing but heights")
    func smoothsOnlyHeights() throws {
        let original = try BuildR1S1Tests.load()
        let smooth = try HeightSmoother.smooth(original)
        #expect(try HeightSmoother.steps(in: smooth).isEmpty)
        #expect(try HeightSmoother.smooth(smooth) == smooth)          // idempotent: the shipped file is already smooth
        var flat = smooth
        for i in flat.roads.indices { flat.roads[i].centreline = flat.roads[i].centreline.map { Vec3($0.x, 0, $0.z) } }
        var flatOriginal = original
        for i in flatOriginal.roads.indices { flatOriginal.roads[i].centreline = flatOriginal.roads[i].centreline.map { Vec3($0.x, 0, $0.z) } }
        #expect(flat == flatOriginal)
    }

    @Test("the smoother removes a step it is given and leaves the decks alone")
    func removesAStep() throws {
        var route = try BuildR1S1Tests.load()
        let i = try #require(route.roads.firstIndex { $0.id == "rt03" })
        route.roads[i].centreline[0].y = 7
        route.roads[i - 1].centreline[route.roads[i - 1].centreline.count - 1].y = 6.2
        #expect(try HeightSmoother.steps(in: route).count >= 1)
        let fixed = try HeightSmoother.smooth(route)
        #expect(try HeightSmoother.steps(in: fixed).isEmpty)
        #expect(fixed.roads[i].centreline.map(\.y).max() == 7)
    }
}

@Suite("Side-road bridges clear the carriageway (T-051)")
struct BridgeClearanceTests {
    @Test("the shipped route has no road surface crossing another 0.3 to 5 m above or below it")
    func noLowCrossings() throws {
        #expect(try BridgeClearance.crossings(in: BuildR1S1Tests.load()).isEmpty)
    }

    @Test("the cut side road is a stub closed by its own block; the one too short to hold a block clear of the ring is dropped with its link")
    func cutRoadsAreClosed() throws {
        let route = try BuildR1S1Tests.load()
        let id = "sd23124794_450555149_b"
        let r = try #require(route.roads.first { $0.id == RoadID(id) })
        let end = try #require(r.centreline.last)
        let total = Polyline(r.centreline).total
        #expect(abs((r.drivableLengthMetres ?? -1) - total) < 0.05, "\(id)")
        #expect(r.centreline.allSatisfy { $0.y == r.centreline[0].y })
        #expect(r.speedLimits.last.map { $0.toMetres <= total + 0.01 } == true)
        let block = try #require(route.props.first { $0.kind == "block.\(r.blockKind ?? "")" && hypot($0.pose.position.x - end.x, $0.pose.position.z - end.z) < 0.1 }, "\(id) has a block at its end")
        #expect(block.solid)
        #expect(route.junctions.flatMap(\.links).filter { $0.from.road == r.id || $0.to.road == r.id }.count == 1)
        // The 2 m stub on the A406 roundabout could not hold its barrier clear of the ring: road, link, junction, block are gone.
        #expect(!route.roads.contains { $0.id == "sd556736878_34966128_f" })
        #expect(!route.junctions.contains { $0.id == "j34966128" })
        #expect(!route.props.contains { $0.kind == "block.roadClosedBarrier" && hypot($0.pose.position.x + 3021.8, $0.pose.position.z + 1199.58) < 1 })
        for l in route.junctions.flatMap(\.links) {
            #expect(route.roads.contains { $0.id == l.from.road } && route.roads.contains { $0.id == l.to.road })
        }
    }

    @Test("no solid prop overlaps the surface of a route, opposing or junction road")
    func noSolidPropOnACarriageway() throws {
        let route = try BuildR1S1Tests.load()
        let carriageways = route.roads.filter { $0.role != .sideRoad && $0.role != .scenery }   // the test name: route, opposing, junction
        for p in route.props where p.solid {
            #expect(BridgeClearance.overlaps(p, carriageways).isEmpty, "\(p.kind) at \(p.pose.position.x), \(p.pose.position.z)")
        }
    }

    /// The original (pre-cut) deck of a shipped side road, rebuilt on the shipped file so the pipeline has work to do.
    private func withOldDeck() throws -> (route: RouteSectionData, index: Int) {
        var route = try BuildR1S1Tests.load()
        let i = try #require(route.roads.firstIndex { $0.id == "sd23124794_450555149_b" })
        route.roads[i].centreline = [Vec3(-2782.06, 0, -1189.13), Vec3(-2795.42, 0.95, -1167.54), Vec3(-2800.42, 2.09, -1147.42), Vec3(-2799.6, 0, -1121.36), Vec3(-2784.24, 0, -1073.38)]
        route.roads[i].drivableLengthMetres = Polyline(route.roads[i].centreline).total
        let k = try #require(route.props.firstIndex { $0.kind.hasPrefix("block.") && hypot($0.pose.position.x + 2798.26, $0.pose.position.z + 1158.08) < 1 })
        route.props[k].pose = Pose(position: Vec3(-2784.24, 0, -1073.38), yaw: 0)
        return (route, i)
    }

    @Test("a cut road with no block kind, or no block near its old end, makes the pipeline throw")
    func failsClosedWithoutBlock() throws {
        var (route, i) = try withOldDeck()
        let original = route
        route.props.removeAll { $0.kind.hasPrefix("block.") && hypot($0.pose.position.x + 2784.24, $0.pose.position.z + 1073.38) < 1 }
        #expect(throws: PipelineError.self) { try BridgeClearance.apply(route) }
        route = original
        route.roads[i].blockKind = nil
        #expect(throws: PipelineError.self) { try BridgeClearance.apply(route) }
    }

    @Test("a crossing left after cutting makes the pipeline throw")
    func failsClosedOnCrossingLeft() throws {
        var (route, _) = try withOldDeck()
        // A route-role road crossing the same crossed road is not a side road, so it is never cut and the crossing stays.
        var rogue = try #require(route.roads.first { $0.role == .opposing })
        rogue.id = "rogue"
        rogue.role = .route
        rogue.centreline = [Vec3(-2830, 0, -1140), Vec3(-2795, 1.2, -1140), Vec3(-2770, 0, -1140)]
        route.roads.append(rogue)
        #expect(throws: PipelineError.self) { try BridgeClearance.apply(route) }
    }

    /// The old deck, with a junction road laid right under the whole stub, so no block can sit clear of it.
    private func withRingUnderStub() throws -> (route: RouteSectionData, index: Int) {
        var (route, i) = try withOldDeck()
        var ring = try #require(route.roads.first { $0.role == .junction })
        ring.id = "ringUnderStub"
        ring.centreline = [Vec3(-2782.06, 0, -1189.13), Vec3(-2795.42, 0, -1167.54), Vec3(-2798.3, 0, -1150)]
        route.roads.append(ring)
        return (route, i)
    }

    @Test("a stub that cannot hold its block clear of a junction road is dropped with its block and links")
    func dropsRoadThatCannotBeClosedClear() throws {
        let (route, i) = try withRingUnderStub()
        let id = route.roads[i].id
        let fixed = try BridgeClearance.apply(route)
        #expect(!fixed.roads.contains { $0.id == id })
        #expect(fixed.props.count == route.props.count - 1)
        #expect(!fixed.junctions.flatMap(\.links).contains { $0.from.road == id || $0.to.road == id })
        #expect(try BridgeClearance.crossings(in: fixed).isEmpty)
    }

    @Test("dropping a road that another record still names makes the pipeline throw")
    func failsClosedOnDanglingReference() throws {
        var (route, i) = try withRingUnderStub()
        route.cameras[0].enforcesRoad = route.roads[i].id
        #expect(throws: PipelineError.self) { try BridgeClearance.apply(route) }
    }

    @Test("a side road whose deck crosses a carriageway 1.3 m up is cut before it; the cut is idempotent and moves nothing else")
    func cutsAndIsIdempotent() throws {
        // Put the old deck back: the file already holds the fix, so rebuild the problem on a copy.
        let original = try BuildR1S1Tests.load()
        let (route, i) = try withOldDeck()
        #expect(try !BridgeClearance.crossings(in: route).isEmpty)
        let fixed = try BridgeClearance.apply(route)
        #expect(try BridgeClearance.crossings(in: fixed).isEmpty)
        #expect(try BridgeClearance.apply(fixed) == fixed)
        #expect(fixed.roads.count == original.roads.count)
        #expect(fixed.roads.enumerated().allSatisfy { $0.offset == i || $0.element == original.roads[$0.offset] })
        #expect(fixed.junctions == original.junctions)
    }

    @Test("duplicate road ids and non-finite heights are rejected with an error")
    func smootherRejectsBadInput() throws {
        var route = try BuildR1S1Tests.load()
        var dup = route
        dup.roads.append(dup.roads[0])
        #expect(throws: PipelineError.self) { try HeightSmoother.smooth(dup) }
        route.roads[0].centreline[0].y = .nan
        #expect(throws: PipelineError.self) { try HeightSmoother.smooth(route) }
        #expect(throws: PipelineError.self) { try HeightSmoother.steps(in: route) }
        #expect(throws: PipelineError.self) { try BridgeClearance.crossings(in: route) }
    }
}

@Suite("Lane-drop start tapers (T-058a)")
struct TaperBuildTests {
    @Test("a road with fewer lanes than the road before it gets half the lost width on each side")
    func taperFromLaneDrop() throws {
        func road(_ id: String, lanes: Int, from x: Double) -> BuiltRoad {
            let line = Polyline([Vec3(x, 0, 0), Vec3(x - 200, 0, 0)])
            let data = RoadData(id: RoadID(id), roadClass: .trunk, role: .route, ref: nil, centreline: line.pts,
                                lanes: (0..<lanes).map { _ in LaneData(kind: .general, widthMetres: 3.65, busHours: nil, rightLine: "dashed") },
                                speedLimits: [], drivableLengthMetres: nil, blockKind: nil, isBusRoute: false,
                                structure: .ground, kerbs: .init(left: true, right: true), source: [])
            return BuiltRoad(data: data, line: line, ways: [])
        }
        var roads = [road("rt01", lanes: 5, from: 0), road("rt02", lanes: 3, from: -200), road("rt03", lanes: 3, from: -400)]
        try RouteBuilder.applyStartTapers(&roads, tuning: Fixture.tuning)
        #expect(roads[0].data.startTaper == nil)
        #expect(roads[2].data.startTaper == nil)
        let t = try #require(roads[1].data.startTaper)
        #expect(t.leftMetres == 3.65 && t.rightMetres == 3.65 && t.lengthMetres == 80)
        let e = roads[1].data.drivableEdges(atDistance: 0)
        #expect(abs(e.left + 9.125) < 1e-9 && abs(e.right - 9.125) < 1e-9)       // meets the 5-lane road's edges
        let extent = roads[1].lineExtent(at: 0, margin: 0.5)
        #expect(abs(extent.left - 9.625) < 1e-9 && abs(extent.right - 9.625) < 1e-9)
    }
}

@Suite("Lane links at route joints (T-063)")
struct JointLinkTests {
    static func road(_ id: String, lanes: Int, from x: Double = 0) -> RoadData {
        RoadData(id: RoadID(id), roadClass: .trunk, role: .route, ref: nil, centreline: [Vec3(x, 0, 0), Vec3(x + 100, 0, 0)],
                 lanes: Array(repeating: LaneData(kind: .general, widthMetres: 3.65, busHours: nil, rightLine: "dashed"), count: lanes),
                 speedLimits: [], drivableLengthMetres: nil, blockKind: nil, isBusRoute: false, structure: .ground,
                 kerbs: RoadData.KerbSides(left: false, right: false), source: [])
    }

    func pairs(_ a: Int, _ b: Int) -> [[Int]] {
        JointLinks.links(from: Self.road("a", lanes: a), to: Self.road("b", lanes: b, from: 100)).map { [$0.from.lane, $0.to.lane] }
    }

    @Test("equal lane counts link lane to lane")
    func same() { #expect(pairs(3, 3) == [[0, 0], [1, 1], [2, 2]]) }

    @Test("a road that gains two lanes (3 to 5, centred) links each lane to the lane level with it")
    func widens() { #expect(pairs(3, 5) == [[0, 1], [1, 2], [2, 3]]) }

    @Test("5 to 3 lanes: the outer lanes end on the nearest lane, the others line up")
    func drops() { #expect(pairs(5, 3) == [[0, 0], [1, 0], [2, 1], [3, 2], [4, 2]]) }

    @Test("a change of one lane is a tie on both sides: the lower lane, and no two lanes of the narrower road share a link")
    func oddChange() {
        #expect(pairs(2, 3) == [[0, 0], [1, 1]])
        #expect(pairs(3, 2) == [[0, 0], [1, 0], [2, 1]])
    }
}

@Suite("Committed r1s1 lane links (T-063)")
struct R1S1JointLinkTests {
    @Test("every link between two route roads in r1s1.route.json is the one JointLinks finds from the geometry")
    func committedLinksMatchTheRule() throws {
        let route = try BuildR1S1Tests.load()
        let byID = Dictionary(uniqueKeysWithValues: route.roads.map { ($0.id, $0) })
        let path = route.routePath.roads
        var checked = 0
        for (a, b) in zip(path, path.dropFirst()) {
            let junction = try #require(route.junctions.first { j in j.links.contains { $0.from.road == a && $0.to.road == b } })
            let committed = junction.links.filter { $0.from.road == a && $0.to.road == b }
            let expected = JointLinks.links(from: try #require(byID[a]), to: try #require(byID[b]))
            #expect(committed == expected, "\(a) to \(b)")
            checked += 1
        }
        #expect(checked == path.count - 1)
    }
}

@Suite("Committed r1s1 opposing links (T-063)")
struct R1S1OpposingLinkTests {
    @Test("each opposing road that another starts at has the links JointLinks finds, in a junction called jo_<road>")
    func committedOpposingLinks() throws {
        let route = try BuildR1S1Tests.load()
        let opposing = route.roads.filter { $0.role == .opposing }
        var chained = 0
        for a in opposing.sorted(by: { $0.id < $1.id }) {
            guard let b = JointLinks.next(after: a, in: opposing) else { continue }
            let junction = try #require(route.junctions.first { $0.id == JunctionID("jo_\(a.id.rawValue)") }, "\(a.id)")
            #expect(junction.links == JointLinks.links(from: a, to: b), "\(a.id) to \(b.id)")
            chained += 1
        }
        #expect(chained == 19)
    }
}
