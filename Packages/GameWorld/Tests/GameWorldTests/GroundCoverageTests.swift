import CoreContracts
import simd
import Foundation
import Testing
@testable import GameWorld

/// T-077: looking straight down anywhere near the route must hit some up-facing surface (no sky through the ground).
private func loadR1S1() throws -> RouteSectionData {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return try TuningLoader(source: .directory(url.appending(path: "data/routes"))).loadRoute(SectionID("r1s1"))
}

/// World-space up-facing triangles in a 2D bucket grid.
private struct TopDownIndex {
    static let cell = 8.0
    struct Tri { var a, b, c: Vec2 }
    var buckets: [Int64: [Tri]] = [:]

    static func key(_ x: Int, _ z: Int) -> Int64 { Int64(x) << 32 ^ Int64(z & 0xffff_ffff) }

    init(_ sink: TileSink) {
        for (key, kinds) in sink.tiles {
            let o = TileSink.origin(of: key)
            for batch in kinds.values {
                for t in stride(from: 0, to: batch.indices.count, by: 3) {
                    let i = batch.indices[t]
                    guard batch.normals[Int(i)].y > 0.05 else { continue }
                    func p(_ k: Int) -> Vec2 { let v = batch.positions[Int(batch.indices[t + k])]; return Vec2(Double(v.x) + o.x, Double(v.z) + o.z) }
                    let tri = Tri(a: p(0), b: p(1), c: p(2))
                    let lo = simd_min(tri.a, simd_min(tri.b, tri.c)), hi = simd_max(tri.a, simd_max(tri.b, tri.c))
                    for x in Int((lo.x / Self.cell).rounded(.down))...Int((hi.x / Self.cell).rounded(.down)) {
                        for z in Int((lo.y / Self.cell).rounded(.down))...Int((hi.y / Self.cell).rounded(.down)) {
                            buckets[Self.key(x, z), default: []].append(tri)
                        }
                    }
                }
            }
        }
    }

    func covered(_ p: Vec2) -> Bool {
        let e = 1e-4
        guard let list = buckets[Self.key(Int((p.x / Self.cell).rounded(.down)), Int((p.y / Self.cell).rounded(.down)))] else { return false }
        for t in list {
            func s(_ u: Vec2, _ v: Vec2) -> Double { (v.x - u.x) * (p.y - u.y) - (v.y - u.y) * (p.x - u.x) }
            let d1 = s(t.a, t.b), d2 = s(t.b, t.c), d3 = s(t.c, t.a)
            if (d1 >= -e && d2 >= -e && d3 >= -e) || (d1 <= e && d2 <= e && d3 <= e) { return true }
        }
        return false
    }
}

@Suite struct GroundCoverageTests {
    @Test("T-077: no sky through the ground within 30 m of any route or opposing road (vertical rays)")
    func noHolesBesideTheRoute() throws {
        let route = try loadR1S1()
        let geometry = RouteGeometry(route: route)
        let index = TopDownIndex(geometry.sink)
        var misses: [String] = []
        for road in route.roads where road.role == .route || road.role == .opposing {
            let pts = road.centreline.map { Vec2($0.x, $0.z) }
            for i in 0..<(pts.count - 1) {
                let d = pts[i + 1] - pts[i], len = simd_length(d)
                guard len > 0.1 else { continue }
                let fwd = d / len, right = Vec2(-fwd.y, fwd.x)
                var s = 0.0
                while s < len {
                    for k in -40...40 {
                        let p = pts[i] + fwd * s + right * (Double(k) * 0.75)
                        if !index.covered(p), geometry.sink.tiles[TileSink.key(for: Vec3(p.x, 0, p.y))] != nil, misses.count < 12 { misses.append("\(road.id) x=\(Int(p.x)) z=\(Int(p.y))") }
                    }
                    s += 2.5
                }
            }
        }
        #expect(misses.isEmpty, "uncovered: \(misses)")
    }
}
