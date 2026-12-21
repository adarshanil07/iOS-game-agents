// Owner: gameplay-engineer (T-052). Diagnostics: where the debug autopilot gets crash penalties on r1s1.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

/// Port of RunSession.autopilotInput so the crash spots can be examined headless.
struct AutopilotPort {
    let road: RoadGraph
    var roadIndex = 0
    var progress = 0.0
    let routeRoads: [RoadID]
    let mphPerMps = 2.2369362920544
    /// Cruise speed as a fraction of the limit, and the cap in m/s (the default is the slow debug autopilot; a careful driver sits at the limit).
    var cruiseFactor = 0.9
    var cruiseCap = 22.0
    init(road: RoadGraph) { self.road = road; routeRoads = road.sections.flatMap(\.routePath.roads) }
    var currentRoad: RoadID { routeRoads[min(roadIndex, routeRoads.count - 1)] }

    mutating func input(_ state: RunState) -> PlayerInput {
        let player = state.player
        guard roadIndex < routeRoads.count else { return fullBrake }
        var roadID = routeRoads[roadIndex]
        if progress >= road.geometricLength(of: roadID) - 2, roadIndex + 1 < routeRoads.count {
            roadIndex += 1; progress = 0; roadID = routeRoads[roadIndex]
        }
        let p = player.pose.position
        // The lane nearest the car (never a lane that does not exist on this road), so a lane drop is a gentle drift.
        var lane = LaneRef(road: roadID, lane: 0)
        var nearest = Double.infinity
        for i in 0..<road.lanes(of: roadID).count {
            let candidate = LaneRef(road: roadID, lane: i)
            guard let q = road.pose(on: candidate, atDistance: progress + 4) else { continue }
            let dist = (q.position.x - p.x) * (q.position.x - p.x) + (q.position.z - p.z) * (q.position.z - p.z)
            if dist < nearest { nearest = dist; lane = candidate }
        }
        var best = progress, bestDistance = Double.infinity
        var d = progress
        while d <= progress + 12 {
            if let q = road.pose(on: lane, atDistance: d) {
                let dist = (q.position.x - p.x) * (q.position.x - p.x) + (q.position.z - p.z) * (q.position.z - p.z)
                if dist < bestDistance { bestDistance = dist; best = d }
            }
            d += 0.5
        }
        progress = best
        guard let target = road.pose(on: lane, atDistance: best + 8) else { return fullBrake }
        let desired = DMath.atan2(-(target.position.x - p.x), -(target.position.z - p.z))
        let error = DMath.wrap(desired - player.pose.yaw)
        let steer = botSteer(error: error)          // T-095: inverts the steering response curve
        let limitMph = min(road.speedLimitMph(on: roadID, atDistance: best), road.speedLimitMph(on: roadID, atDistance: best + 40))
        let cruise = min(cruiseCap, Double(limitMph) / mphPerMps * cruiseFactor, bendSpeedLimit(graph: road, lane: lane, progress: best))
        var input = PlayerInput(steer: steer, throttle: player.speedMps < cruise ? 0.7 : 0, brake: 0)
        if player.speedMps > cruise + 1 { input.throttleQ = 0; input.brakeQ = 128 }
        let stopping = player.speedMps * player.speedMps / 12
        if let signal = road.signal(controlling: lane),
           let aspect = state.signals.first(where: { $0.id == signal.id })?.aspect, aspect != .green {
            let remaining = signal.stopLineDistance - best - 3
            if remaining > -2, remaining < stopping + 8 { input.throttleQ = 0; input.brakeQ = 255 }
        }
        let forward = (x: -DMath.sin(player.pose.yaw), z: -DMath.cos(player.pose.yaw))
        let lookAhead = max(10, stopping + 8)
        for other in state.vehicles where other.id != player.id {
            let dx = other.pose.position.x - p.x, dz = other.pose.position.z - p.z
            let ahead = dx * forward.x + dz * forward.z
            if ahead > 0, ahead < lookAhead, abs(dx * forward.z - dz * forward.x) < 2.4 { input.throttleQ = 0; input.brakeQ = 255; break }
        }
        return input
    }
}

@Suite struct DrivingR1S1AutopilotTests {
    @Test("T-052: a Nippy-sized car centred in any lane of any route road, over its full length (except the end of the last road), is never judged off the road")
    func laneScanFindsNoOffRoadBox() throws {
        let graph = try loadR1S1Graph()
        let sim = try Simulation(setup: driveSetup(mode: .freeRoam, section: "r1s1", seed: 1_406_001), tuning: emptyRoadTuning(), road: graph)
        let size = sim.state.player.size
        var hits: [String] = []
        let roads = graph.sections.flatMap(\.routePath.roads)
        for roadID in roads {
            // The last road ends at the finish, where the nose leaves the map; every other road is scanned to its end.
            let length = graph.geometricLength(of: roadID)
            let scanEnd = roadID == roads.last ? length - size.x / 2 : length
            for lane in 0..<graph.lanes(of: roadID).count {
                var d = 0.0
                while d <= scanEnd {
                    if let pose = graph.pose(on: LaneRef(road: roadID, lane: lane), atDistance: d) {
                        let car = VehicleState(id: VehicleID(1), kind: sim.state.player.kind, pose: pose, speedMps: 20, steerAngle: 0, lane: nil,
                                               indicator: .none, lights: [], spinning: false, size: size)
                        if let off = RoadEdges.offRoadPoint(car, road: graph) { hits.append("\(roadID) lane \(lane) d \(d) len \(length) lanes \(graph.lanes(of: roadID).count) yaw \(pose.yaw) off \(off) at \(pose.position)") }
                    }
                    d += 2
                }
            }
        }
        #expect(hits.isEmpty, "\(hits.count) hits, first: \(hits.prefix(8))")
    }

    @Test("T-052: the lane-nearest autopilot drives r1s1 to the finish with no contact and no penalty, for two van seeds")
    func autopilotPortHasNoContacts() throws {
        let graph = try loadR1S1Graph()
        for van in [UInt64(11), 987_654] {
            var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", seed: 1_406_001, vanSeed: van),
                                     tuning: loadTuning(), road: graph)
            var ap = AutopilotPort(road: graph)
            var contacts: [String] = []
            for _ in 0..<(60 * 400) {
                for c in sim.tick(ap.input(sim.state)).contacts { contacts.append("tick \(sim.state.tick) \(c.severity) \(c.other)") }
                if case .ended = sim.state.phase { break }
            }
            #expect(contacts.isEmpty, "van \(van): \(contacts)")
            #expect(sim.state.penalties.isEmpty)
            #expect(sim.state.route.distanceAlongMetres > graph.routeLengthMetres - 60)
        }
    }
}
