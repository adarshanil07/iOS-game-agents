// Owner: gameplay-engineer (T-118). Review shoulds of T-098: sloped junctions, the barrier normal on the line, line bands on mitred bends.
import Testing
import CoreContracts
@testable import RoadNetwork

@Suite struct RoadSurfaceT118Tests {
    @Test("T-118: a junction on a slope reports the plane's height and a tilted normal, and is found at that height")
    func slopedJunctionHeightAndNormal() throws {
        var section = SyntheticRoute.sectionV2()
        let index = try #require(section.junctions.firstIndex { $0.id == "jn2" })
        let flat = try #require(section.junctions[index].surface)
        // Rises 5 % along +x (x 100...140: 0 to 2 m) and 2 % along -z.
        let outline = flat.outline.map { Vec3($0.x, 0.05 * ($0.x - 100) - 0.02 * ($0.z + 280), $0.z) }
        let surface = try #require(JunctionSurface(outline: outline, islands: [], kerbHeightMetres: 0))
        section.junctions[index].surface = surface
        let graph = try RoadGraph(sections: [section])
        let p = Vec3(105, 0, -270)
        let expected = 0.05 * 5 - 0.02 * (-270 + 280)
        let sample = try #require(graph.surface(at: Vec3(p.x, expected, p.z)))
        #expect(abs(sample.height - expected) < 1e-9, "height \(sample.height) expected \(expected)")
        let norm = (0.05 * 0.05 + 0.02 * 0.02 + 1).squareRoot()
        #expect(abs(sample.normal.x - -0.05 / norm) < 1e-9 && abs(sample.normal.y - 1 / norm) < 1e-9 && abs(sample.normal.z - 0.02 / norm) < 1e-9)
        #expect(graph.junction(at: Vec3(p.x, expected, p.z)) == "jn2")
        #expect(graph.junction(at: Vec3(p.x, expected + 5, p.z)) == nil, "a point 5 m above the slope is another level")
        #expect(graph.junction(at: Vec3(135, 1.7, -270)) == "jn2", "the far end is 1.5 m above the near end, still found at its own height")
    }

    @Test("T-118: a flat junction keeps height and an up normal")
    func flatJunctionIsUnchanged() throws {
        let graph = try RoadGraph(sections: [SyntheticRoute.sectionV2()])
        let s = try #require(graph.surface(at: Vec3(105, 0, -270)))
        #expect(s.height == 0 && s.normal == Vec3(0, 1, 0))
    }

    @Test("T-118: exactly on a barrier line the normal is the stored outward side, and it is a unit vector")
    func barrierNormalOnTheLine() throws {
        let graph = try RoadGraph(sections: [SyntheticRoute.sectionV2()])
        // The right-edge steel beam runs along x = 13.475 (travel is -z, so the stored left normal is (-1, 0)).
        let hit = try #require(graph.barrier(near: Vec3(13.475, 0, -100), maxDistance: 1))
        #expect(hit.distance == 0)
        #expect(hit.normal == Vec2(-1, 0))
        let off = try #require(graph.barrier(near: Vec3(13.475 + 1e-9, 0, -100), maxDistance: 1))
        #expect(off.normal == Vec2(1, 0), "a hair on the far side flips it")
    }

    @Test("T-118: lane dividers stay painted lines through a bend, where the mitred lane lines turn")
    func dividersAreLinesAtABend() throws {
        let angle = 12.0 * Double.pi / 180
        var section = SyntheticRoute.section()
        section.roads[0].centreline = [Vec3(0, 0, 0), Vec3(0, 0, -100), Vec3(-100 * DMath.sin(angle), 0, -100 - 100 * DMath.cos(angle))]
        let graph = try RoadGraph(sections: [section])
        let lanes = graph.lanes(of: "A").count
        #expect(lanes >= 2)
        for d in stride(from: 90.0, through: 110.0, by: 0.5) {
            for l in 0..<(lanes - 1) {
                let a = try #require(graph.pose(on: LaneRef(road: "A", lane: l), atDistance: d))
                let b = try #require(graph.pose(on: LaneRef(road: "A", lane: l + 1), atDistance: d))
                let mid = Vec3((a.position.x + b.position.x) / 2, 0, (a.position.z + b.position.z) / 2)
                #expect(graph.surface(at: mid)?.kind == .line, "divider \(l)/\(l + 1) at d=\(d) reads \(String(describing: graph.surface(at: mid)?.kind))")
                let lane = try #require(graph.surface(at: a.position))
                #expect(lane.kind == .asphalt, "lane \(l) centre at d=\(d) reads \(lane.kind)")
            }
        }
    }
}

@Suite struct RoadSurfaceLevelBandTests {
    /// T-118: three parallel pieces 1 m wide-apart in plan whose levels step 0.45 m (each pair of neighbours is within the 0.5 m band,
    /// the outer two are not). The answer must not depend on the order the roads (hence segments) are stored in.
    @Test("T-118: three overlapping segments at stepped levels give the same surface in every storage order")
    func levelChoiceIsOrderIndependent() throws {
        func road(_ id: String, x: Double, y: Double) -> RoadData {
            SyntheticRoute.road(id, role: .opposing, [Vec3(x, y, 0), Vec3(x, y, -100)], lanes: 2, width: 3.5, limits: [SyntheticRoute.limit(100, 30)])
        }
        let roads = [road("P", x: 1000, y: 0), road("Q", x: 1001, y: 0.45), road("R", x: 1002, y: 0.9)]
        let orders = [[0, 1, 2], [0, 2, 1], [1, 0, 2], [1, 2, 0], [2, 0, 1], [2, 1, 0]]
        var answers = Set<String>()
        for order in orders {
            var section = SyntheticRoute.section()
            section.roads += order.map { roads[$0] }
            let graph = try RoadGraph(sections: [section])
            // At 1001, y 0.45: P (0.45 away in level, 1 m in plan), Q (0 level, on its axis), R (0.45 level, 1 m): all in the band of the
            // closest level (Q, dy 0); Q is nearest in plan.
            let s = try #require(graph.surface(at: Vec3(1001, 0.45, -50)))
            answers.insert(s.road?.rawValue ?? "nil")
            // At 1000.2, y 0.45: closest level is Q (0), band covers P and R too; P is nearest in plan.
            let t = try #require(graph.surface(at: Vec3(1000.2, 0.45, -50)))
            answers.insert("t" + (t.road?.rawValue ?? "nil"))
        }
        #expect(answers == ["Q", "tP"], "\(answers)")
    }
}
