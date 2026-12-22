import CoreContracts
import Foundation
import simd
import Testing
@testable import GameWorld

private func bld(_ id: String, _ w: Double, _ d: Double, facade: String = "render", height: Double = 6.4, at o: Vec2 = .zero) -> BuildingData {
    BuildingData(id: BuildingID(id), footprint: [o, o + [w, 0], o + [w, d], o + [0, d]], baseHeight: 0, heightMetres: height,
                 roof: "flat", facade: facade, shopSlot: nil, source: [])
}

@Suite struct WorldBuildingPlanTests {
    private let noRoads = BuildingPlan.RoadIndex([])

    @Test("residential footprints fall back to the semi-detached house")
    func residentialFallback() throws {
        let p = try #require(BuildingPlan.place(bld("a", 9, 8), roads: noRoads))
        #expect(p.type == .semi)
    }

    @Test("a tagged shed becomes the retail shed, and a very large one the industrial unit")
    func retailShed() throws {
        #expect(try #require(BuildingPlan.place(bld("s", 30, 20, facade: "shed"), roads: noRoads)).type == .retail)
        #expect(try #require(BuildingPlan.place(bld("t", 50, 40, facade: "shed"), roads: noRoads)).type == .industrial)
    }

    @Test("long narrow footprints become terraces and mid-size ones flats")
    func terraceAndFlats() throws {
        #expect(try #require(BuildingPlan.place(bld("t", 18, 7), roads: noRoads)).type == .terrace)
        #expect(try #require(BuildingPlan.place(bld("f", 20, 14), roads: noRoads)).type == .flats)
    }

    @Test("the plan is deterministic and seeded from the id, not the process")
    func deterministic() {
        #expect(BuildingPlan.seed(BuildingID("b6065001")) == BuildingPlan.seed(BuildingID("b6065001")))
        #expect(BuildingPlan.seed(BuildingID("b6065001")) != BuildingPlan.seed(BuildingID("b6065002")))
        #expect(BuildingPlan.seed(BuildingID("a")) == 0xaf63dc4c8601ec8c)   // FNV-1a of "a"
    }

    @Test("L-shaped footprints and tiny sheds keep the baked box")
    func skipsOddShapes() {
        let l = BuildingData(id: BuildingID("l"), footprint: [[0, 0], [20, 0], [20, 4], [4, 4], [4, 20], [0, 20]], baseHeight: 0,
                             heightMetres: 6, roof: "flat", facade: "render", shopSlot: nil, source: [])
        #expect(BuildingPlan.place(l, roads: noRoads) == nil)
        #expect(BuildingPlan.place(bld("tiny", 3, 3), roads: noRoads) == nil)
    }

    @Test("the front (+Z of the model) turns to the nearest road")
    func facesRoad() throws {
        let road = RoadData.testStraight(from: Vec3(-20, 0, -10), to: Vec3(40, 0, -10))
        let index = BuildingPlan.RoadIndex([road])
        let p = try #require(BuildingPlan.place(bld("f", 10, 8, at: [0, 0]), roads: index))
        // Road lies at -z of the building: front must be -z, so the model is turned half a turn.
        let front = SIMD2(sin(p.yaw), cos(p.yaw))
        #expect(front.y < -0.99)
        let north = RoadData.testStraight(from: Vec3(-20, 0, 40), to: Vec3(40, 0, 40))
        let q = try #require(BuildingPlan.place(bld("f", 10, 8, at: [0, 0]), roads: BuildingPlan.RoadIndex([north])))
        #expect(cos(q.yaw) > 0.99)
    }

    @Test("the model transform lands the footprint on the OSM rectangle")
    func transformFits() throws {
        let p = try #require(BuildingPlan.place(bld("a", 20, 8, at: [100, 50]), roads: noRoads))
        let m = BuildingPlan.modelTransform(p)
        let corner = m * SIMD4<Float>(0.5, 0, 0.5, 1)   // unit-cube corner is scaled by nominal size separately
        #expect(corner.y == 0)
        #expect(abs(m.columns.3.x - 110) < 0.01 && abs(m.columns.3.z - 54) < 0.01)
        #expect(abs(simd_length(SIMD3(m.columns.0.x, m.columns.0.y, m.columns.0.z)) * p.type.nominalWidth - (p.width + 0.04)) < 0.01)
    }

    @Test("LOD bands by distance and nothing beyond the stream radius")
    @MainActor func lodBands() {
        #expect(BuildingStreamer.lod(forDistance: 10, radius: 450) == 0)
        #expect(BuildingStreamer.lod(forDistance: 100, radius: 450) == 1)
        #expect(BuildingStreamer.lod(forDistance: 300, radius: 450) == 2)
        #expect(BuildingStreamer.lod(forDistance: 451, radius: 450) == nil)
    }

    @Test("LOD bands have 10 m of hysteresis, so a building at an edge does not flicker")
    @MainActor func lodHysteresis() {
        // 75 m is past the 70 m edge but inside the margin: a LOD0 building stays LOD0, a LOD1 building stays LOD1.
        #expect(BuildingStreamer.lod(forDistance: 75, radius: 450, previous: 0) == 0)
        #expect(BuildingStreamer.lod(forDistance: 75, radius: 450, previous: 1) == 1)
        #expect(BuildingStreamer.lod(forDistance: 81, radius: 450, previous: 0) == 1)
        #expect(BuildingStreamer.lod(forDistance: 65, radius: 450, previous: 1) == 1)
        #expect(BuildingStreamer.lod(forDistance: 59, radius: 450, previous: 1) == 0)
        #expect(BuildingStreamer.lod(forDistance: 185, radius: 450, previous: 1) == 1)
        #expect(BuildingStreamer.lod(forDistance: 191, radius: 450, previous: 1) == 2)
        #expect(BuildingStreamer.lod(forDistance: 175, radius: 450, previous: 2) == 2)
        #expect(BuildingStreamer.lod(forDistance: 169, radius: 450, previous: 2) == 1)
        #expect(BuildingStreamer.lod(forDistance: 451, radius: 450, previous: 2) == nil)
    }

    @Test("a missing LOD file falls back to the baked boxes instead of aborting the load")
    @MainActor func missingLODFallsBack() async throws {
        struct Missing: Error {}
        let a = try await BuildingAssets.loadOrFallback { throw Missing() }
        #expect(a.houses.isEmpty && a.roofs.isEmpty)
        let streamer = BuildingStreamer(placements: [], assets: a, radius: 450)
        #expect(streamer.entities.isEmpty)
        await #expect(throws: CancellationError.self) { _ = try await BuildingAssets.loadOrFallback { throw CancellationError() } }
    }

    @Test("the real route plans most footprints, only with known types", .timeLimit(.minutes(1)))
    func realRoute() throws {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let route = try TuningLoader(source: .directory(url.appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
        let plan = BuildingPlan.plan(route)
        #expect(plan.count > route.buildings.count / 3)
        #expect(plan == BuildingPlan.plan(route))
        let counts = Dictionary(grouping: plan, by: \.type).mapValues(\.count)
        print("T-135 plan: \(plan.count) of \(route.buildings.count)", counts.sorted { $0.key.rawValue < $1.key.rawValue })
        #expect(plan.allSatisfy { $0.width >= $0.depth && $0.width / $0.type.nominalWidth < 6 })
    }
}

extension RoadData {
    /// Minimal road for plan tests.
    static func testStraight(from a: Vec3, to b: Vec3) -> RoadData {
        RoadData(id: RoadID("t"), roadClass: .primary, role: .route, ref: nil, centreline: [a, b],
                 lanes: [LaneData(kind: .general, widthMetres: 3.65, busHours: nil, rightLine: "solid")],
                 speedLimits: [], drivableLengthMetres: nil, blockKind: nil, isBusRoute: false, structure: .ground,
                 kerbs: .init(left: true, right: true), source: [])
    }
}
