// Owner: gameplay-engineer (T-022). Queries run every frame for every vehicle: keep them cheap.
import Foundation
import Testing
import CoreContracts
@testable import RoadNetwork

@Suite struct RoadGraphPerformanceTests {
    /// Generous bounds (debug build, loaded CI machine). The design target is a few microseconds per query.
    @Test func locateAveragesWellUnderTheBudget() throws {
        let graph = try loadR1S1()
        let section = try #require(graph.sections.first)
        var points: [Vec3] = []
        for id in section.routePath.roads {
            let n = Int(graph.length(of: id) / 20)
            for k in 0..<max(n, 1) { points.append(try #require(graph.pose(on: LaneRef(road: id, lane: 0), atDistance: Double(k) * 20)).position) }
        }
        let rounds = 20
        var hits = 0
        let clock = ContinuousClock()
        let elapsed = clock.measure {
            for _ in 0..<rounds { for p in points where graph.locate(p, maxDistance: 5) != nil { hits += 1 } }
        }
        let perCall = Double(elapsed.components.attoseconds) / 1e12 / Double(rounds * points.count)   // microseconds
        let seconds = Double(elapsed.components.seconds) * 1e6 / Double(rounds * points.count)
        #expect(hits == rounds * points.count)
        #expect(perCall + seconds < 200, "locate averaged \(perCall + seconds) us")
    }

    @Test func lineOfSightAndRoutePositionStayCheap() throws {
        let graph = try loadR1S1()
        let a = Vec3(-1000, 0, -720), b = Vec3(-1200, 30, -650)
        let rounds = 5000
        let clock = ContinuousClock()
        var visible = 0
        let elapsed = clock.measure {
            for i in 0..<rounds {
                if graph.lineOfSight(from: a, to: b) { visible += 1 }
                _ = graph.routePosition(of: Vec3(-1000 + Double(i % 50), 0, -720))
            }
        }
        let us = (Double(elapsed.components.attoseconds) / 1e12 + Double(elapsed.components.seconds) * 1e6) / Double(rounds)
        #expect(visible >= 0)
        #expect(us < 400, "los + routePosition averaged \(us) us")
    }
}
