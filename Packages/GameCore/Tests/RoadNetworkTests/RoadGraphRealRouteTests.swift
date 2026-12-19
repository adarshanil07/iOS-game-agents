// Owner: gameplay-engineer (T-022). The shipped r1s1 route file through the real loader and graph.
import Foundation
import Testing
import CoreContracts
@testable import RoadNetwork

/// Loads `data/routes/r1s1.route.json` from the repository (fail closed: a missing file is an error).
func loadR1S1() throws -> RoadGraph {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }     // <repo>/Packages/GameCore/Tests/RoadNetworkTests/<file> -> <repo>
    let file = url.appendingPathComponent("data/routes/r1s1.route.json")
    return try RoadGraph(routeFile: try Data(contentsOf: file))
}

@Suite struct RoadGraphRealRouteTests {
    let graph: RoadGraph

    init() throws { graph = try loadR1S1() }

    @Test func routeLengthAndStartPoseMatchTheFile() {
        #expect(abs(graph.routeLengthMetres - 5289.78) < 0.01)
        #expect(graph.startPose.position == Vec3(0, 0, 0))
        #expect(abs(graph.startPose.yaw - 0.38351) < 1e-9)
    }

    @Test func routeRoadsChainToTheRouteLength() throws {
        let section = try #require(graph.sections.first)
        let last = try #require(section.routePath.roads.last)
        let end = try #require(graph.routeOffset(of: last)) + graph.geometricLength(of: last)
        #expect(abs(end - graph.routeLengthMetres) < 0.1)
    }

    @Test func laneCountsAtKnownDistances() throws {
        func lanes(atRoute d: Double) throws -> Int {
            let section = try #require(graph.sections.first)
            for id in section.routePath.roads.reversed() {
                if let off = graph.routeOffset(of: id), off <= d { return graph.lanes(of: id).count }
            }
            return 0
        }
        #expect(try lanes(atRoute: 100) == 2)
        #expect(try lanes(atRoute: 1100) == 3)      // rt06
        #expect(try lanes(atRoute: 1320) == 5)      // rt07
        #expect(try lanes(atRoute: 3000) == 3)      // rt14
        #expect(try lanes(atRoute: 5000) == 3)      // rt20
        #expect(try lanes(atRoute: 4000) == 2)      // rt15
    }

    @Test func speedLimitsAtKnownDistances() {
        #expect(graph.speedLimitMph(on: "rt01", atDistance: 100) == 50)
        #expect(graph.speedLimitMph(on: "rt02", atDistance: 40) == 40)      // the bridge
        #expect(graph.speedLimitMph(on: "rt14", atDistance: 600) == 50)
    }

    @Test func locateFindsTheRightRoadAtTheStartAndMidRoute() throws {
        let start = try #require(graph.locate(graph.startPose.position, maxDistance: 3))
        #expect(start.lane.road == "rt01")
        #expect(start.distance < 0.5)
        let ref = LaneRef(road: "rt14", lane: 1)
        let pose = try #require(graph.pose(on: ref, atDistance: 700))
        let back = try #require(graph.locate(pose.position, maxDistance: 2))
        #expect(back.lane == ref)
        #expect(abs(back.distance - 700) < 0.05)
    }

    @Test func routePositionAlongTheWholeRouteIsMonotonicAndOnCarriageway() throws {
        var last = -1.0
        var d = 5.0
        while d < graph.routeLengthMetres - 5 {
            let section = try #require(graph.sections.first)
            let id = try #require(section.routePath.roads.last { (graph.routeOffset(of: $0) ?? .infinity) <= d })
            let off = try #require(graph.routeOffset(of: id))
            let pose = try #require(graph.pose(on: LaneRef(road: id, lane: 0), atDistance: d - off))
            let rp = try #require(graph.routePosition(of: pose.position))
            #expect(rp.onRouteCarriageway)
            #expect(abs(rp.distanceAlongMetres - d) < 2.0)    // lane-0 offsets on curves move the projection a little
            #expect(rp.distanceAlongMetres > last - 2.0)
            last = rp.distanceAlongMetres
            d += 50
        }
    }

    @Test func everyRoadLeavingThroughAJunctionHasSuccessorsForItsLinkedLanes() {
        var linked = 0
        for j in graph.junctions {
            for link in j.links where graph.length(of: link.from.road) >= graph.geometricLength(of: link.from.road) - 1e-6 {
                linked += 1
                #expect(graph.successors(of: link.from).contains(link.to))
            }
        }
        #expect(linked > 20)
    }

    @Test func routeCarriagewayIsConnectedEndToEnd() throws {
        let section = try #require(graph.sections.first)
        let roads = section.routePath.roads
        for (a, b) in zip(roads, roads.dropFirst()) {
            let reach = (0..<graph.lanes(of: a).count).flatMap { graph.successors(of: LaneRef(road: a, lane: $0)) }
            #expect(reach.contains { $0.road == b }, "no link from \(a) to \(b)")
        }
    }

    @Test func camerasAndVansAreLoadedAsData() {
        #expect(graph.cameras.count == 6)
        #expect(graph.cameras.filter { $0.type == .mobileVan }.count == 4)
        #expect(graph.cameras.filter { $0.type == .fixedSpeed }.map(\.id) == ["r1s1_cam1", "r1s1_cam2"])
        #expect(graph.signals.count == 7)
        #expect(graph.signal(controlling: LaneRef(road: "rt18", lane: 0))?.id == "sg1499717949")   // nearest of its two stop lines
    }

    @Test func opposingCarriagewaysArePairedWithRouteRoads() {
        #expect(graph.opposingRoads(of: "rt14").contains("op130751517") || !graph.opposingRoads(of: "rt14").isEmpty)
        #expect(graph.role(of: "op130751517") == .opposing)
    }

    @Test func undergroundSectionIsUnderCoverAndOpenRoadIsNot() throws {
        let tunnelPose = try #require(graph.pose(on: LaneRef(road: "rt16", lane: 0), atDistance: 60))
        #expect(graph.isUnderCover(tunnelPose.position))
        #expect(!graph.isUnderCover(graph.startPose.position))
        let above = Vec3(tunnelPose.position.x, 80, tunnelPose.position.z)
        #expect(!graph.lineOfSight(from: above, to: tunnelPose.position))
    }

    @Test func bridgeDeckIsToldApartFromTheRoadUnderIt() throws {
        let deck = try #require(graph.pose(on: LaneRef(road: "rt03", lane: 0), atDistance: 100))
        let there = try #require(graph.locate(deck.position, maxDistance: 2))
        #expect(there.lane.road == "rt03")
        #expect(deck.position.y > 5)
    }
}

/// T-048: heights are continuous where roads link.
@Suite struct RoadGraphHeightContinuityTests {
    private func route() throws -> RouteSectionData {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let data = try Data(contentsOf: url.appendingPathComponent("data/routes/r1s1.route.json"))
        return try JSONDecoder().decode(RouteSectionData.self, from: data)
    }

    @Test func linkedRoadEndsMeetWithin5cmInHeight() throws {
        let r = try route()
        let roads = Dictionary(uniqueKeysWithValues: r.roads.map { ($0.id, $0) })
        var checked = 0
        for j in r.junctions {
            for l in j.links {
                let a = try #require(roads[l.from.road]?.centreline.last)
                let b = try #require(roads[l.to.road]?.centreline.first)
                #expect(abs(a.y - b.y) <= 0.05, "\(l.from.road) -> \(l.to.road)")
                checked += 1
            }
        }
        #expect(checked > 40)
        // Carriageways that meet end to end without a junction record (same plan point).
        var ends: [(RoadID, Vec3)] = []
        for road in r.roads { if let f = road.centreline.first, let l = road.centreline.last { ends += [(road.id, f), (road.id, l)] } }
        for i in ends.indices { for k in (i + 1)..<ends.count where ends[i].0 != ends[k].0 {
            let (p, q) = (ends[i].1, ends[k].1)
            if abs(p.x - q.x) < 0.05, abs(p.z - q.z) < 0.05 { #expect(abs(p.y - q.y) <= 0.05, "\(ends[i].0) / \(ends[k].0)") }
        } }
    }

    @Test func noRoadIsSteeperThanDrivable() throws {
        for road in try route().roads {
            for (a, b) in zip(road.centreline, road.centreline.dropFirst()) {
                let run = ((b.x - a.x) * (b.x - a.x) + (b.z - a.z) * (b.z - a.z)).squareRoot()
                if run > 0.5 { #expect(abs(b.y - a.y) / run <= 0.12, "\(road.id)") }
            }
        }
    }

    /// T-051: no road surface crosses another with a height gap between 0.3 m and 5 m (the car would drive through it).
    @Test func noRoadSurfaceCrossesAnotherInTheDriveThroughBand() throws {
        let roads = try route().roads
        func hit(_ a: Vec3, _ b: Vec3, _ c: Vec3, _ e: Vec3) -> (Double, Double)? {
            let rx = b.x - a.x, rz = b.z - a.z, sx = e.x - c.x, sz = e.z - c.z
            let den = rx * sz - rz * sx
            guard abs(den) > 1e-9 else { return nil }
            let t = ((c.x - a.x) * sz - (c.z - a.z) * sx) / den, u = ((c.x - a.x) * rz - (c.z - a.z) * rx) / den
            return (0...1).contains(t) && (0...1).contains(u) ? (t, u) : nil
        }
        var crossings = 0
        for i in roads.indices {
            for j in roads.indices where j > i {
                for (a, b) in zip(roads[i].centreline, roads[i].centreline.dropFirst()) {
                    for (c, e) in zip(roads[j].centreline, roads[j].centreline.dropFirst()) {
                        guard let (t, u) = hit(a, b, c, e) else { continue }
                        crossings += 1
                        let gap = abs((a.y + t * (b.y - a.y)) - (c.y + u * (e.y - c.y)))
                        #expect(!(0.3...5.0).contains(gap), "\(roads[i].id) x \(roads[j].id): \(gap) m")
                    }
                }
            }
        }
        #expect(crossings > 0)
    }

    /// T-051 fix round 1: a solid prop's rotated footprint never touches the surface (centre line distance below half
    /// the summed lane widths) of a route, opposing or junction road, so a car near the kerb cannot hit a barrier.
    @Test func noSolidPropOverlapsARouteOpposingOrJunctionRoadSurface() throws {
        let data = try route()
        let carriageways = data.roads.filter { $0.role != .sideRoad }
        func dist(_ p: (Double, Double), _ a: Vec3, _ b: Vec3) -> Double {
            let dx = b.x - a.x, dz = b.z - a.z, l2 = dx * dx + dz * dz
            let t = l2 == 0 ? 0 : min(max(((p.0 - a.x) * dx + (p.1 - a.z) * dz) / l2, 0), 1)
            return ((p.0 - a.x - t * dx) * (p.0 - a.x - t * dx) + (p.1 - a.z - t * dz) * (p.1 - a.z - t * dz)).squareRoot()
        }
        var solids = 0
        for prop in data.props where prop.solid {
            solids += 1
            let (c, s) = (cos(prop.pose.yaw), sin(prop.pose.yaw))
            let hx = prop.size.x / 2, hz = prop.size.z / 2
            var corners: [(Double, Double)] = []
            for i in 0...16 { for j in 0...4 {
                let u = -hx + 2 * hx * Double(i) / 16, v = -hz + 2 * hz * Double(j) / 4
                corners.append((prop.pose.position.x + u * c + v * s, prop.pose.position.z - u * s + v * c))
            } }
            for road in carriageways where road.centreline.count > 1 {
                let half = road.lanes.reduce(0) { $0 + $1.widthMetres } / 2
                let nearest = corners.map { p in zip(road.centreline, road.centreline.dropFirst()).map { dist(p, $0, $1) }.min() ?? .infinity }.min() ?? .infinity
                #expect(nearest >= half - 0.01, "\(prop.kind) at \(prop.pose.position.x), \(prop.pose.position.z) overlaps \(road.id) by \(half - nearest) m")
            }
        }
        #expect(solids > 0)
    }
}
