// T-097 map pipeline v2: geometry helpers and the shipped r1s1 route file in format 2.
import CoreContracts
import Foundation
import Testing
@testable import MapPipelineCore

@Suite("T-097 map pipeline v2")
struct V2Tests {
    @Test("offsetPolyline puts positive offsets on the right of travel")
    func offsetRight() {
        // Travelling north (-z): right is +x.
        let out = offsetPolyline([Vec3(0, 0, 0), Vec3(0, 0, -10)], by: 3)
        #expect(abs(out[0].x - 3) < 1e-9 && abs(out[1].x - 3) < 1e-9)
    }

    @Test("a ring of road with a hole becomes one outline and one island, arms included")
    func rasterRing() {
        var mask = Mask(min: Vec2(-30, -30), max: Vec2(30, 30), cell: 0.5, pad: 12)
        // Ring of radius 15 m, 7 m wide, as 24 quads, plus one arm to the east.
        for k in 0..<24 {
            let a0 = Double(k) / 24 * 2 * .pi, a1 = Double(k + 1) / 24 * 2 * .pi
            let r0 = 11.5, r1 = 18.5
            mask.stamp(quad: [Vec2(r0 * cos(a0), r0 * sin(a0)), Vec2(r1 * cos(a0), r1 * sin(a0)), Vec2(r1 * cos(a1), r1 * sin(a1)), Vec2(r0 * cos(a1), r0 * sin(a1))])
        }
        mask.stamp(quad: [Vec2(15, -3), Vec2(40, -3), Vec2(40, 3), Vec2(15, 3)])
        mask.close(radius: 2)
        let loops = mask.loops().map { simplifyLoop($0, tolerance: 0.3) }
        let areas = loops.map { abs(areaNorthUp($0)) }.sorted()
        #expect(loops.count == 2)
        // The island (about pi * 11.5^2) is the hole; the outer loop is much larger.
        #expect(abs(areas[0] - Double.pi * 11.5 * 11.5) < 40)
        #expect(areas[1] > Double.pi * 18.5 * 18.5)   // the outer loop encloses the island and the arm
        #expect(loops.allSatisfy { $0.count < 400 })
    }

    @Test("vertical smoothing keeps both end heights and lowers the steepest slope")
    func smoothing() {
        let pts = (0...20).map { Vec3(Double($0) * 10, $0 < 10 ? 0 : min(Double($0 - 10) * 0.8, 6), 0) }
        let out = Structures.smoothedHeights(pts)
        #expect(out.first?.y == pts.first?.y && out.last?.y == pts.last?.y)
        #expect(Structures.maxGrade(out) < Structures.maxGrade(pts))
        #expect(Structures.maxGrade(pts) > 0.07)
    }

    @Test("the level data for r1s1 carries the expectations the OSM checks need")
    func levelHasExpectations() throws {
        let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        let level = try Commands.loadLevel(repoRoot: root, section: "r1s1").section
        #expect((level.lanesByStretch?.count ?? 0) >= 10)
        #expect((level.flyovers?["layer0"]?.ways.count ?? 0) == 9)
        #expect((level.merges?.count ?? 0) == 4 && (level.exits?.count ?? 0) == 3)
    }

    @Test("shipped r1s1 is format 2 with scenery, pairing, edges, junction surfaces, structures and terrain")
    func shippedRouteIsV2() throws {
        let route = try BuildR1S1Tests.load()
        #expect(route.formatVersion == 2)
        #expect(route.roads.filter { $0.role == .scenery }.count > 100)
        let byID = Dictionary(uniqueKeysWithValues: route.roads.map { ($0.id, $0) })
        for r in route.roads where r.pairedRoad != nil {
            #expect(byID[r.pairedRoad!] != nil && (r.reservationWidthMetres ?? -1) >= 0, "\(r.id)")
        }
        #expect(route.roads.filter { $0.role == .route }.allSatisfy { $0.pairedRoad != nil && $0.edges?.right.edgeLine == true })
        #expect(route.roads.filter { $0.role != .scenery }.allSatisfy { $0.edges != nil })
        let ring = route.junctions.compactMap(\.surface).max { $0.outline.count < $1.outline.count }
        #expect(ring != nil && !(ring?.islands.isEmpty ?? true) && ring!.islands.allSatisfy(\.raised))
        #expect(route.junctions.compactMap(\.surface).allSatisfy { areaNorthUp($0.outline.map { Plan.xz($0) }) > 0 })
        #expect(route.structures.decks.count >= 10 && route.structures.piers.count > 20 && route.structures.walls.count >= 2)
        #expect(route.terrain != nil && route.terrain!.heights.contains { $0 < -1 })
        #expect(route.markings.contains { $0.kind == .chevrons } && route.markings.contains { $0.kind == .arrow })
        #expect(route.junctions.filter { $0.surface == nil }.allSatisfy { !$0.links.isEmpty })
    }

    @Test("every bridge road has a deck and every scenery road has centreline of two or more points")
    func decksAndScenery() throws {
        let route = try BuildR1S1Tests.load()
        let decked = Set(route.structures.decks.flatMap(\.roads))
        for r in route.roads where r.structure == .bridge { #expect(decked.contains(r.id), "\(r.id)") }
        #expect(route.roads.filter { $0.role == .scenery }.allSatisfy { $0.centreline.count >= 2 && $0.drivableLengthMetres == nil })
    }
}
