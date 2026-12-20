// T-057: the shared edge rule for lane drops (D-A19).
import CoreContracts
import Foundation
import Testing

@Suite struct DrivableEdgesTests {
    /// Three 3.65 m lanes, 200 m long, heading north (-Z).
    private func road(_ taper: StartTaper?, drivable: Double? = nil) -> RoadData {
        let lane = LaneData(kind: .general, widthMetres: 3.65, busHours: nil, rightLine: "dashed")
        return RoadData(id: RoadID("rt09"), roadClass: .trunk, role: .route, ref: "A406",
                        centreline: [Vec3(0, 0, 0), Vec3(0, 0, -120), Vec3(0, 0, -200)], lanes: [lane, lane, lane],
                        speedLimits: [LimitSpan(fromMetres: 0, toMetres: 200, mph: 50, verified: false)],
                        drivableLengthMetres: drivable, blockKind: nil, isBusRoute: false, structure: .ground,
                        kerbs: .init(left: true, right: true), source: [], startTaper: taper)
    }

    private func dot(_ a: Vec2, _ b: Vec2) -> Double { a.x * b.x + a.y * b.y }

    private func decode(_ json: String) throws -> StartTaper {
        try JSONDecoder().decode(StartTaper.self, from: Data(json.utf8))
    }

    @Test func edgesCloseInLinearlyAndIndependently() throws {
        let taper: StartTaper = try #require(StartTaper(leftMetres: 3.65, rightMetres: 1.825, lengthMetres: 80))
        let r = road(taper)
        let expected: [(d: Double, left: Double, right: Double)] = [
            (-5, -9.125, 7.3), (0, -9.125, 7.3), (40, -7.3, 6.3875), (80, -5.475, 5.475), (200, -5.475, 5.475)
        ]
        for e in expected {
            let edges = r.drivableEdges(atDistance: e.d)
            #expect(abs(edges.left - e.left) < 1e-9, "left at \(e.d)")
            #expect(abs(edges.right - e.right) < 1e-9, "right at \(e.d)")
        }
        #expect(r.drivableEdges(atDistance: 80).leftSlope == 0)
        #expect(r.drivableEdges(atDistance: .nan) == road(nil).drivableEdges(atDistance: 0))
    }

    @Test func roadWithoutTaperIsTheLaneWidthEverywhere() {
        for d in [-1.0, 0, 50, 200] {
            let e = road(nil).drivableEdges(atDistance: d)
            #expect(e.left == -e.right && abs(e.right - 5.475) < 1e-9 && e.leftSlope == 0 && e.rightSlope == 0)
        }
    }

    @Test(arguments: [true, false])
    func normalIsPerpendicularToTheAngledKerbAndPointsOut(onRight: Bool) throws {
        let taper: StartTaper = try #require(StartTaper(leftMetres: 3.65, rightMetres: 3.65, lengthMetres: 80))
        let r = road(taper)
        let forward = Vec2(0, -1), right = Vec2(1, 0)
        func kerb(_ d: Double) -> Vec2 {
            let e = r.drivableEdges(atDistance: d)
            return forward * d + right * (onRight ? e.right : e.left)
        }
        let n = r.drivableEdges(atDistance: 20).outwardNormal(onRight: onRight, forward: forward)
        #expect(abs(dot(n, kerb(60) - kerb(20))) < 1e-9)
        #expect(abs(dot(n, n) - 1) < 1e-12)
        #expect(dot(n, right) * (onRight ? 1 : -1) > 0.9)
        // Driving straight on at 30 m/s meets the kerb at about 1.4 m/s: a scrape.
        let into = dot(forward * 30, n)
        #expect(into > 1 && into < 1.5)
        // Past the taper the normal is square to the road.
        #expect(r.drivableEdges(atDistance: 90).outwardNormal(onRight: onRight, forward: forward) == right * (onRight ? 1 : -1))
    }

    @Test func invalidTapersAreRejected() {
        let bad: [(Double, Double, Double)] = [
            (-1, 2, 80), (2, -1, 80), (2, 2, 0), (2, 2, -80), (0, 0, 80), (.nan, 2, 80), (2, .infinity, 80),
            (2, 2, .nan), (2, 2, .infinity), (3.65, 0, 30)
        ]
        for (l, r, n) in bad { #expect(StartTaper(leftMetres: l, rightMetres: r, lengthMetres: n) == nil, "\(l) \(r) \(n)") }
        #expect(throws: DecodingError.self) { try decode(#"{"leftMetres":-1,"rightMetres":2,"lengthMetres":80}"#) }
        #expect(throws: DecodingError.self) { try decode(#"{"leftMetres":4,"rightMetres":4,"lengthMetres":20}"#) }
        #expect(throws: DecodingError.self) { try decode(#"{"leftMetres":4,"lengthMetres":80}"#) }
    }

    @Test func taperLongerThanTheRoadIsRejected() throws {
        let long = try #require(StartTaper(leftMetres: 3.65, rightMetres: 3.65, lengthMetres: 201))
        let ok = try #require(StartTaper(leftMetres: 3.65, rightMetres: 3.65, lengthMetres: 80))
        for bad in [road(long), road(ok, drivable: 60)] {
            #expect(!bad.startTaperFits)
            let data = try JSONEncoder().encode(bad)
            #expect(throws: DecodingError.self) { try JSONDecoder().decode(RoadData.self, from: data) }
        }
        #expect(road(ok).startTaperFits && road(nil).startTaperFits)
    }

    @Test func codingIsAdditive() throws {
        let plain = road(nil), data = try JSONEncoder().encode(plain)
        #expect(!String(decoding: data, as: UTF8.self).contains("startTaper"))
        #expect(try JSONDecoder().decode(RoadData.self, from: data) == plain)
        // Every optional field set, so the hand-written decoder cannot drop one unnoticed.
        var full = road(StartTaper(leftMetres: 3.65, rightMetres: 1.825, lengthMetres: 80), drivable: 150)
        full.blockKind = "roadworks"; full.isBusRoute = true; full.structure = .bridge
        full.source = [SourceRef(kind: .osmWay, id: "1")]
        #expect(try JSONDecoder().decode(RoadData.self, from: JSONEncoder().encode(full)) == full)
    }
}
