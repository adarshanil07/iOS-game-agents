// Owner: map-data task (gameplay-engineer). T-020c: camera matching, van candidates, build self-audit, fetch caching.
import CoreContracts
import Foundation
import Testing
@testable import MapPipelineCore

/// A throwaway repo root holding the invented section, its OSM cache and a banned list.
struct TempRepo {
    var root: URL
    var route: URL { root.appending(path: "data/routes/tsec.route.json") }

    static func make(bannedNames: [String] = ["Acme"], level: LevelSection? = nil) throws -> TempRepo {
        let root = FileManager.default.temporaryDirectory.appending(path: "mappipeline-\(UUID().uuidString)", directoryHint: .isDirectory)
        let fm = FileManager.default
        for d in ["data/levels", "data/tuning", "build/map-cache/tsec", "secrets"] {
            try fm.createDirectory(at: root.appending(path: d), withIntermediateDirectories: true)
        }
        let section = Fixture.sectionJSON(cameras: [Fixture.route1Camera])
        try Data(#"{"id":"t","osmRef":"A999","sections":[\#(section)]}"#.utf8).write(to: root.appending(path: "data/levels/t.json"))
        try Data(#"{"defaultLaneWidthMetres":3.65,"laneDropTaperMetres":80,"defaultSlipLaneWidthMetres":3.5,"sideRoads":{"drivableLengthMetres":200,"minDrivableLengthMetres":30,"blockKinds":["roadworks"],"sceneryBeyondBlockMetres":60}}"#.utf8)
            .write(to: root.appending(path: "data/tuning/world.json"))
        try Data(#"{"signals":{"greenSeconds":20,"amberSeconds":3,"redSeconds":25,"redAmberSeconds":2},"mobileVan":{"verge":{"lateralOffsetOutsideEdgeLineMetres":1.5}}}"#.utf8)
            .write(to: root.appending(path: "data/tuning/enforcement.json"))
        try Fixture.osmJSON().write(to: root.appending(path: "build/map-cache/tsec/osm.json"))
        try Data(bannedNames.joined(separator: "\n").utf8).write(to: root.appending(path: "secrets/banned.txt"))
        return TempRepo(root: root)
    }
    var bannedPath: String { root.appending(path: "secrets/banned.txt").path(percentEncoded: false) }
}

@Suite("T-020c cameras and vans")
struct CameraMatchingTests {
    @Test("a camera on the opposite carriageway enforces its own way, not the route")
    func oppositeCarriageway() throws {
        let opp = Fixture.camera(id: "tsec_cam2", at: Fixture.x(-900, -15), extra: #","osmWay":501,"carriageway":"eastbound","enforcesPlayerRoute":false"#)
        let route = try Fixture.build(level: Fixture.section(cameras: [Fixture.route1Camera, opp]))
        let cam = try #require(route.cameras.first { $0.id.rawValue == "tsec_cam2" })
        #expect(cam.enforcesRoad.rawValue == "op501")
        #expect(!route.routePath.roads.contains(cam.enforcesRoad))
        #expect(abs(cam.triggerDistance - 1100) < 5)   // the opposing way runs the other direction: 2000 - 900
        // The route camera still enforces the route.
        #expect(route.cameras.first { $0.id.rawValue == "tsec_cam1" }?.enforcesRoad == route.routePath.roads[0])
    }

    @Test("build throws if a non-enforcing camera would land on a route road")
    func nonEnforcingOnRouteThrows() throws {
        // Claims way 500 (the route) while enforcesPlayerRoute is false.
        let bad = Fixture.camera(id: "tsec_cam2", at: Fixture.x(-900), extra: #","osmWay":500,"carriageway":"eastbound","enforcesPlayerRoute":false"#)
        #expect(throws: PipelineError.build("camera tsec_cam2 does not enforce the player but sits on route way 500")) {
            try Fixture.build(level: Fixture.section(cameras: [bad]))
        }
        // No way given: the nearest carriageway is the route, so it must throw too.
        let noWay = Fixture.camera(id: "tsec_cam3", at: Fixture.x(-900, -1), extra: #","enforcesPlayerRoute":false"#)
        #expect(throws: PipelineError.build("camera tsec_cam3 does not enforce the player but would land on a route road")) {
            try Fixture.build(level: Fixture.section(cameras: [noWay]))
        }
    }

    @Test("van candidates become mobileVan cameras on the route, in level order, outside the left edge")
    func vansCarried() throws {
        func van(_ n: Int, _ at: Int) -> String {
            #"{"id":"tsec_van\#(n)","type":"mobileSpeed","runtimeCameraType":"mobileVan","source":"design","illustrative":true,"carriageway":"westbound","enforcesPlayerRoute":true,"atM":\#(at),"side":"left","limitMph":50}"#
        }
        let route = try Fixture.build(level: Fixture.section(cameras: [Fixture.route1Camera], vans: "[\(van(2, 1200)),\(van(1, 300))]"))
        let vans = route.cameras.filter { $0.type == .mobileVan }
        #expect(vans.map(\.id.rawValue) == ["tsec_van2", "tsec_van1"])   // level order, not sorted
        #expect(abs(vans[0].triggerDistance - 1200) < 5 && abs(vans[1].triggerDistance - 300) < 5)
        #expect(vans.allSatisfy { $0.enforcesRoad == route.routePath.roads[0] && $0.origin == .design && $0.limitMph == 50 })
        // The route runs towards -x, so its left side is +z; the van parks 1.5 m outside the edge line.
        let road = try #require(route.roads.first { $0.role == .route })
        let half = road.lanes.reduce(0) { $0 + $1.widthMetres } / 2
        #expect(abs(abs(vans[0].position.z) - (half + 1.5)) < 0.1)
        #expect(vans[0].position.z > 0)
        let weird = van(1, 300).replacingOccurrences(of: "\"left\"", with: "\"middle\"")
        #expect(throws: PipelineError.build("van candidate tsec_van1 has unknown side middle")) {
            try Fixture.build(level: Fixture.section(cameras: [Fixture.route1Camera], vans: "[\(weird)]"))
        }
        let right = try Fixture.build(level: Fixture.section(cameras: [Fixture.route1Camera], vans: "[\(van(1, 300).replacingOccurrences(of: "\"left\"", with: "\"right\""))]"))
        #expect(right.cameras.first { $0.type == .mobileVan }?.position.z == -vans[0].position.z)
        #expect(route.cameras.first { $0.id.rawValue == "tsec_cam1" } != nil)
    }
}

@Suite("T-020c build self-audit and fetch")
struct HardeningTests {
    @Test("build audits its own output, deletes it and fails on a banned-name hit")
    func buildAuditsOutput() throws {
        // "Test section" is the level's name, which flows into the route file.
        let hit = try TempRepo.make(bannedNames: ["Test section"])
        defer { try? FileManager.default.removeItem(at: hit.root) }
        // A committed route file already in place must survive a failing build untouched (audit runs before the move).
        let existing = Data("committed".utf8)
        try FileManager.default.createDirectory(at: hit.route.deletingLastPathComponent(), withIntermediateDirectories: true)
        try existing.write(to: hit.route)
        #expect(throws: PipelineError.build("banned name hit in the route output (list entries #1); output not written")) {
            try Commands.build(repoRoot: hit.root, section: "tsec", bannedPath: hit.bannedPath) { _ in }
        }
        #expect(try Data(contentsOf: hit.route) == existing)

        let clean = try TempRepo.make(bannedNames: ["Zzyzx"])
        defer { try? FileManager.default.removeItem(at: clean.root) }
        try Commands.build(repoRoot: clean.root, section: "tsec", bannedPath: clean.bannedPath) { _ in }
        #expect(FileManager.default.fileExists(atPath: clean.route.path(percentEncoded: false)))
    }

    static let good = Data(#"{"osm3s":{"timestamp_osm_base":"2026-01-02T03:04:05Z"},"elements":[{"type":"node","id":1}]}"#.utf8)
    static let bounds = LevelSection.Bounds(south: 51.59, west: -0.04, north: 51.61, east: 0.01)

    @Test("an empty, remark or undated Overpass answer is rejected; a real extract is accepted")
    func rejection() {
        #expect(OverpassFetcher.rejection(Self.good) == nil)
        #expect(OverpassFetcher.rejection(Data(#"{"osm3s":{"timestamp_osm_base":"2026-01-02T03:04:05Z"},"elements":[]}"#.utf8)) != nil)
        #expect(OverpassFetcher.rejection(Data(#"{"elements":[],"remark":"runtime error: Query timed out"}"#.utf8)) != nil)
        #expect(OverpassFetcher.rejection(Data(#"{"elements":[{"type":"node","id":1}]}"#.utf8)) != nil)
        #expect(OverpassFetcher.rejection(Data("[]".utf8)) != nil)
    }

    private final class Counter: @unchecked Sendable {   // test-only; accessed from one task at a time
        var calls = 0
    }

    @Test("fetch never caches an error answer, and falls through to the next server for a real one")
    func fetchSkipsBadAnswers() async throws {
        let dir = FileManager.default.temporaryDirectory.appending(path: "fetch-\(UUID().uuidString)", directoryHint: .isDirectory)
        defer { try? FileManager.default.removeItem(at: dir) }
        let file = dir.appending(path: "osm.json")
        let bad = Data(#"{"elements":[],"remark":"runtime error"}"#.utf8)
        func transport(_ answers: [Data]) -> (OverpassFetcher.Transport, Counter) {
            let counter = Counter()
            return ({ request in
                let data = answers[min(counter.calls, answers.count - 1)]
                counter.calls += 1
                return (data, HTTPURLResponse(url: request.url ?? URL(filePath: "/"), statusCode: 200, httpVersion: nil, headerFields: nil) ?? URLResponse())
            }, counter)
        }
        let (allBad, c1) = transport([bad])
        await #expect(throws: PipelineError.self) {
            try await OverpassFetcher.fetch(bounds: Self.bounds, to: file, endpoints: ["https://a.invalid/x", "https://b.invalid/x"], transport: allBad) { _ in }
        }
        #expect(c1.calls == 2)
        #expect(!FileManager.default.fileExists(atPath: file.path(percentEncoded: false)))

        let (second, c2) = transport([bad, Self.good])
        try await OverpassFetcher.fetch(bounds: Self.bounds, to: file, endpoints: ["https://a.invalid/x", "https://b.invalid/x"], transport: second) { _ in }
        #expect(c2.calls == 2)
        #expect(try Data(contentsOf: file) == Self.good)
    }
}
