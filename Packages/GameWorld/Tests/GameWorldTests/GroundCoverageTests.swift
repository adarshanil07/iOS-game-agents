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

    init(_ sink: TileSink, only: SurfaceKind? = nil) {
        for (key, kinds) in sink.tiles {
            let o = TileSink.origin(of: key)
            for (kind, batch) in kinds where only == nil || kind == only {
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

@Suite struct LaneAddKerbTests {
    @Test("T-076: at every lane add the carriageway edge is one line and a kerb joins the narrow kerb to the wide kerb")
    func laneAddEdgeAndKerbAreContinuous() throws {
        let route = try loadR1S1()
        let adds = RouteGeometry.laneAdds(route.roads)
        #expect(adds.count >= 3, "r1s1 has lane adds at rt05/rt06, rt06/rt07 and rt19/rt20")
        let ribbons = RouteGeometry.joinedRibbons(route.roads)
        let geometry = RouteGeometry(route: route)
        let kerbs = TopDownIndex(geometry.sink, only: .kerb)
        for add in adds {
            let a = try #require(ribbons[add.narrow]), b = try #require(ribbons[add.wide])
            let n = a.points.count - 1
            // Same mitred direction on both sides of the joint: the step is a straight line across.
            #expect(simd_length(a.right[n] - b.right[0]) < 1e-9, "\(route.roads[add.wide].id)")
            for sign in [-1.0, 1.0] {
                let oa = (sign < 0 ? a.leftOffset[n] : a.rightOffset[n]), ob = (sign < 0 ? b.leftOffset[0] : b.rightOffset[0])
                let fwd = simd_normalize(Vec3(b.right[0].z, 0, -b.right[0].x))
                // Behind the step line, between the narrow kerb's outer face and the wide kerb's outer face.
                for k in 1...7 {
                    let o = oa + (ob - oa) * Double(k) / 8 + sign * RouteGeometry.kerbWidth / 2
                    let q = b.edge(0, o) - fwd * (RouteGeometry.kerbWidth / 2)
                    #expect(kerbs.covered(Vec2(q.x, q.z)), "step kerb missing at \(route.roads[add.wide].id) side \(sign)")
                }
            }
        }
    }
}
