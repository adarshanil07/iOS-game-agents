// Owner: gameplay-engineer (T-058a). D-A19: the lane drops on r1s1 (rt08 to rt09, rt14 to rt15) and the run end on rt20.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

@Suite struct DrivingLaneDropTests {
    let graph: RoadGraph
    init() throws { graph = try loadR1S1Graph() }

    func makeSim() throws -> Simulation {
        var s = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", seed: 1_406_001), tuning: emptyRoadTuning(), road: graph)
        for _ in 0..<(60 * 4) where s.state.phase != .running { _ = s.step(input: .neutral, dt: s.tickRate.dt) }
        return s
    }

    static let drops: [(from: String, to: String, lanes: Int)] = [("rt08", "rt09", 5), ("rt14", "rt15", 3)]

    @Test("T-058a: the route file has tapers on rt09 and rt15 and nowhere else")
    func onlyTwoTapers() throws {
        var url = URL(fileURLWithPath: #filePath)
        for _ in 0..<5 { url.deleteLastPathComponent() }
        let route = try JSONDecoder().decode(RouteSectionData.self, from: Data(contentsOf: url.appendingPathComponent("data/routes/r1s1.route.json")))
        #expect(route.roads.filter { $0.startTaper != nil }.map(\.id.rawValue).sorted() == ["rt09", "rt15"])
        #expect(route.roads.allSatisfy { $0.startTaperFits })
    }

    @Test("T-058a: any lane held straight on through both lane drops, at 22 and 30 m/s, only scrapes and keeps moving")
    func heldLanesOnlyScrape() throws {
        for drop in Self.drops {
            let from = RoadID(drop.from)
            let length = graph.geometricLength(of: from)
            for lane in 0..<graph.lanes(of: from).count {
                for speed in [22.0, 30.0] {
                    var s = try makeSim()
                    let pose = try #require(graph.pose(on: LaneRef(road: from, lane: lane), atDistance: length - 60))
                    s.placePlayer(pose, speedMps: speed)
                    var events: [GameEvent] = []
                    for _ in 0..<(60 * 8) { events += s.tick(PlayerInput(steer: 0, throttle: 1, brake: 0)) }
                    let bad = events.contacts.filter { $0.severity != .scrape }
                    #expect(bad.isEmpty, "\(drop.from) lane \(lane) at \(speed): \(bad)")
                    #expect(s.state.player.speedMps > 1, "\(drop.from) lane \(lane) at \(speed) stopped: \(s.state.player.speedMps) at \(s.state.player.pose.position) \(events.contacts)")
                    #expect(events.resets.isEmpty)
                    let delta = Plan.xz(s.state.player.pose.position) - Plan.xz(pose.position)
                    let moved = dot(delta, delta).squareRoot()
                    #expect(moved > 50, "\(drop.from) lane \(lane) at \(speed) only moved \(moved) m")
                }
            }
        }
    }

    @Test("T-058a: merging into the outer lane within the taper gives no contact")
    func mergeWithinTaperIsClean() throws {
        for drop in Self.drops {
            let from = RoadID(drop.from), to = RoadID(drop.to)
            let length = graph.geometricLength(of: from)
            // The lane of the wider road that sits furthest out; merge to the outermost lane of the narrow road.
            for lane in [0, graph.lanes(of: from).count - 1] {
                let target = lane == 0 ? 0 : graph.lanes(of: to).count - 1
                for speed in [22.0, 30.0] {
                    var s = try makeSim()
                    let pose = try #require(graph.pose(on: LaneRef(road: from, lane: lane), atDistance: length - 20))
                    s.placePlayer(pose, speedMps: speed)
                    var events: [GameEvent] = []
                    let goal = LaneRef(road: to, lane: target)
                    var progress = 0.0
                    for _ in 0..<(60 * 5) {
                        let p = s.state.player
                        // Same steering as the autopilot: aim at the goal lane 10 m ahead of the nearest point on it.
                        var best = progress, bestDistance = Double.infinity
                        var d = progress
                        while d <= progress + 12 {
                            if let q = graph.pose(on: goal, atDistance: d) {
                                let dist = dot(Plan.xz(q.position) - Plan.xz(p.pose.position), Plan.xz(q.position) - Plan.xz(p.pose.position))
                                if dist < bestDistance { bestDistance = dist; best = d }
                            }
                            d += 0.5
                        }
                        progress = best
                        let q = try #require(graph.pose(on: goal, atDistance: best + 24))   // T-095: a longer aim point for the slip-limited car
                        let desired = DMath.atan2(-(q.position.x - p.pose.position.x), -(q.position.z - p.pose.position.z))
                        let steer = botSteer(error: DMath.wrap(desired - p.pose.yaw))   // same 24 m aim point as above
                        events += s.tick(PlayerInput(steer: steer, throttle: p.speedMps < speed ? 0.7 : 0, brake: 0))
                    }
                    #expect(events.contacts.isEmpty, "\(drop.from) lane \(lane) at \(speed): \(events.contacts)")
                }
            }
        }
    }

    @Test("T-058a: locate in the taper gives the outermost lane of the narrow road, and route distance never goes backwards")
    func locateAndRouteDistanceAcrossTheJoint() throws {
        for drop in Self.drops {
            let from = RoadID(drop.from), to = RoadID(drop.to)
            let length = graph.geometricLength(of: from)
            for lane in 0..<graph.lanes(of: from).count {
                let start = try #require(graph.pose(on: LaneRef(road: from, lane: lane), atDistance: length - 20))
                let f = DMath.forward(yaw: start.yaw)
                var last = -Double.infinity
                var d = 0.0
                while d <= 100 {
                    let p = Vec3(start.position.x + f.x * d, start.position.y, start.position.z + f.y * d)
                    if let r = graph.routePosition(of: p) {
                        #expect(r.distanceAlongMetres >= last - 1e-6, "\(drop.from) lane \(lane) d \(d): \(r.distanceAlongMetres) < \(last)")
                        last = r.distanceAlongMetres
                    }
                    d += 0.25
                }
            }
            // A point 1 m beyond the right-hand outer lane edge, inside the taper, belongs to the outermost lane of the
            // narrow road (the slip roads leave on the left, so the right side has no other surface).
            let narrow = graph.lanes(of: to)
            let outer = try #require(graph.pose(on: LaneRef(road: to, lane: narrow.count - 1), atDistance: 30))
            let r = DMath.right(yaw: outer.yaw)
            let off = narrow[narrow.count - 1].widthMetres / 2 + 1.0
            let p = Vec3(outer.position.x + r.x * off, outer.position.y, outer.position.z + r.y * off)
            let loc = try #require(graph.locate(p, maxDistance: 1))
            #expect(loc.lane == LaneRef(road: to, lane: narrow.count - 1), "\(loc)")
        }
    }

    @Test("T-058a: taperNormal leans forward along the angled kerb, and is nil off a taper")
    func taperNormalRules() throws {
        let to = RoadID("rt09")
        let pose = try #require(graph.pose(on: LaneRef(road: to, lane: 0), atDistance: 30))
        let r = DMath.right(yaw: pose.yaw), f = DMath.forward(yaw: pose.yaw)
        // Left of lane 0 at d = 30: beyond the lane edge by 0.3 m, still inside the taper edge (3.65 m * 50/80 = 2.28 m).
        let edge = 3.65 * 1.5 + 3.65 * (1 - 30.0 / 80)                                      // outer edge offset at d = 30
        let atEdge = Vec3(pose.position.x - r.x * (edge - 3.65), pose.position.y, pose.position.z - r.y * (edge - 3.65))
        let beyond = Vec3(atEdge.x - r.x * 0.2, atEdge.y, atEdge.z - r.y * 0.2)
        let n = try #require(graph.taperNormal(near: beyond, maxDistance: 1))
        #expect(abs(n.x * n.x + n.y * n.y - 1) < 1e-9)
        #expect(n.x * -r.x + n.y * -r.y > 0.99)                                              // points off the left edge
        #expect(n.x * f.x + n.y * f.y > 0.04)                                                // leans forward: the kerb closes in
        // Well past the taper there is nothing to report.
        let late = try #require(graph.pose(on: LaneRef(road: to, lane: 0), atDistance: 120))
        let r2 = DMath.right(yaw: late.yaw)
        let late2 = Vec3(late.position.x - r2.x * 2.2, late.position.y, late.position.z - r2.y * 2.2)
        #expect(graph.taperNormal(near: late2, maxDistance: 1) == nil)
    }

    @Test("T-058a: a car held in any lane of the last road finishes the run in the tick its nose reaches the end, never hitting it")
    func lastRoadFinishesBeforeTheEnd() throws {
        let last = try #require(graph.sections.flatMap(\.routePath.roads).last)
        let length = graph.geometricLength(of: last)
        for lane in 0..<graph.lanes(of: last).count {
            for speed in [22.0, 30.0] {
                var s = try makeSim()
                let start = try #require(graph.pose(on: LaneRef(road: last, lane: lane), atDistance: max(0, length - 150)))
                let end = try #require(graph.pose(on: LaneRef(road: last, lane: lane), atDistance: length))
                s.placePlayer(start, speedMps: speed)
                var outcome: RunOutcome?
                var overAtFinish = Double.infinity
                var events: [GameEvent] = []
                let f = DMath.forward(yaw: end.yaw)
                for _ in 0..<(60 * 30) where outcome == nil {
                    events += s.tick(PlayerInput(steer: 0, throttle: 1, brake: 0))
                    if case .ended(let o) = s.state.phase {
                        outcome = o
                        let p = s.state.player.pose
                        let nose = Vec2(p.position.x + DMath.forward(yaw: p.yaw).x * s.state.player.size.x / 2,
                                        p.position.z + DMath.forward(yaw: p.yaw).y * s.state.player.size.x / 2)
                        overAtFinish = dot(nose - Plan.xz(end.position), f)
                    }
                }
                #expect(outcome == .finished, "lane \(lane) at \(speed): \(String(describing: outcome)) \(s.state.player.pose.position)")
                // The finish is judged in the tick the nose reaches the end, so the nose is never further past the end than
                // one tick of travel, which is inside the kerb tolerance: the end of the road is never hit as a wall.
                #expect(overAtFinish < RoadEdges.toleranceMetres, "lane \(lane) at \(speed): nose \(overAtFinish) m past the end")
                #expect(events.contacts.filter { $0.severity != .scrape }.isEmpty, "lane \(lane) at \(speed): \(events.contacts)")
            }
        }
    }
}
