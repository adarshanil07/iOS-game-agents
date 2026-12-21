// Owner: gameplay-engineer (T-098). Offset lane lines are mitred at road corners: no gaps or overlaps.
import Testing
import CoreContracts
@testable import RoadNetwork

@Suite struct RoadMitreTests {
    /// Largest jump between consecutive lane-line samples, `spacing` metres apart along the road, over every lane of the given roads.
    static func maxLaneStep(_ graph: RoadGraph, roads: [RoadID], spacing: Double) -> (step: Double, road: RoadID, distance: Double) {
        var worst: (step: Double, road: RoadID, distance: Double) = (0, "", 0)
        for road in roads {
            let length = graph.geometricLength(of: road)
            for lane in 0..<graph.lanes(of: road).count {
                let ref = LaneRef(road: road, lane: lane)
                guard var previous = graph.pose(on: ref, atDistance: 0)?.position else { continue }
                var d = spacing
                while d <= length {
                    guard let p = graph.pose(on: ref, atDistance: d)?.position else { break }
                    let dx = p.x - previous.x, dz = p.z - previous.z
                    let step = (dx * dx + dz * dz).squareRoot()
                    if step > worst.step { worst = (step, road, d) }
                    previous = p; d += spacing
                }
            }
        }
        return worst
    }

    @Test func offsetLaneLinesOnR1S1HaveNoJumpAtCorners() throws {
        let graph = try loadR1S1()
        let roads = graph.roadIDs.filter { graph.role(of: $0) != .scenery }
        let worst = Self.maxLaneStep(graph, roads: roads, spacing: 0.25)
        // 0.25 m of travel; the mitre of a sharp corner can stretch it, but never by a metre (the old per-segment offset jumped 0.7 m).
        #expect(worst.step < 0.5, "jump \(worst.step) m on \(worst.road) at \(worst.distance)")
    }

    @Test func aBentRoadKeepsItsOuterLaneContinuous() throws {
        // A 12 degree kink at x = 0, three 3.5 m lanes: the outer lane line is 3.5 m from the centre.
        let a = Vec3(0, 0, 0), b = Vec3(0, 0, -100)
        let angle = 12.0 * Double.pi / 180
        let c = Vec3(-100 * DMath.sin(angle), 0, -100 - 100 * DMath.cos(angle))
        var section = SyntheticRoute.section()
        section.roads[0].centreline = [a, b, c]
        let graph = try RoadGraph(sections: [section])
        let worst = Self.maxLaneStep(graph, roads: ["A"], spacing: 0.1)
        #expect(worst.step < 0.2)
    }

    @Test func mitreVectorsAreSharedAndCapped() {
        let straight = RoadOffset.mitres([(0, 0), (0, -10), (0, -20)])
        #expect(abs(straight[1].x - straight[0].x) < 1e-12 && abs(straight[1].z - straight[0].z) < 1e-12)
        let hairpin = RoadOffset.mitres([(0, 0), (0, -10), (0.1, 0)])
        #expect((hairpin[1].x * hairpin[1].x + hairpin[1].z * hairpin[1].z).squareRoot() <= RoadOffset.maxMitreLength + 1e-9)
    }
}
