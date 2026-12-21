import CoreContracts
import Foundation
import simd
import Testing
@testable import GameWorld

private func loadRoute() throws -> RouteSectionData {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return try TuningLoader(source: .directory(url.appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
}

@Suite struct GeometryRunOnTests {
    @Test("T-116: the road runs on past the camera's far plane behind the start and beyond the end")
    func roadRunsOnPastViewDistance() throws {
        let route = try loadRoute()
        let ext = RouteRunOn.extended(route)
        #expect(ext.roads.count > route.roads.count)
        #expect(Array(ext.roads.prefix(route.roads.count)).map(\.id) == route.roads.map(\.id), "existing roads keep their index")
        let head = try #require(ext.roads.first { $0.id.rawValue.hasSuffix("-runon-head") })
        let first = head.centreline[1]
        let far = head.centreline[0]
        #expect(simd_length(Vec2(far.x - first.x, far.z - first.z)) >= Double(WorldView.farMetres))
    }

    @Test("T-116: every island hole of every junction surface on r1s1 is bridged")
    func everyIslandHoleIsBridged() throws {
        let geo = RouteGeometry(route: try loadRoute())
        #expect(geo.isComplete)
        #expect(geo.unbridgedIslands == 0)
    }

    @Test("T-116: a hole inside a polygon is bridged and counted as bridged")
    func holeIsBridged() {
        let outer = [Vec3(0, 0, 0), Vec3(10, 0, 0), Vec3(10, 0, 10), Vec3(0, 0, 10)]
        let hole = [Vec3(4, 0, 4), Vec3(6, 0, 4), Vec3(6, 0, 6), Vec3(4, 0, 6)]
        let r = HoleTriangulator.triangulate(outer: outer, holes: [hole])
        #expect(r.unbridged == 0)
        #expect(r.triangles.count == 8 + 2) // a square with a square hole and a two-edge bridge: 10 triangles
    }

    @MainActor
    @Test("T-116: with the run-on roads every preset stays inside 150 draws")
    func runOnKeepsDrawBudget() async throws {
        var root = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { root.deleteLastPathComponent() }
        let route = try TuningLoader(source: .directory(root.appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
        let geometry = RouteWorldBuilder.geometry(for: route)
        let world = try RouteWorldBuilder.build(geometry)
        let models = try await SceneModels.load()
        let tuning = try CoreTuning.load(TuningLoader(source: .directory(root.appending(path: "data/tuning"))))
        let maxVehicles = tuning.traffic.maxActiveVehicles
        let vehicleParts = SceneModels.vehicleAssets.map { models.parts(of: $0) }.max() ?? 0
        let propParts = SceneModels.propAssets.map { models.parts(of: $0) }.max() ?? 0
        for preset in WorldView.presets {
            let v = world.visible(from: preset.position, forward: preset.forward, fovDegrees: WorldView.fovDegrees, far: WorldView.farMetres)
            let here = SIMD3<Float>(preset.position.x, 0, preset.position.z)
            let nearProps = geometry.placements.filter {
                simd_length(RenderSpace.position($0.position) * SIMD3<Float>(1, 0, 1) - here) <= WorldView.propActivateMetres
            }.count
            let draws = DrawEstimate.total(tileParts: v.parts, vehicles: maxVehicles, partsPerVehicle: vehicleParts, propParts: nearProps * propParts)
            print("RUNON DRAWS \(preset.id): \(draws)")
            #expect(draws <= 150, "\(preset.id) \(draws) draws")
            #expect(v.triangles < 500_000)
        }
    }

    @Test("T-116: a cancelled geometry build throws instead of returning partial geometry")
    func cancelledBuildThrows() async throws {
        let route = try loadRoute()
        let task = Task { () throws -> Bool in
            withUnsafeCurrentTask { $0?.cancel() }
            _ = try RouteWorldBuilder.geometryOrThrow(for: route)
            return true
        }
        await #expect(throws: CancellationError.self) { try await task.value }
    }
}
