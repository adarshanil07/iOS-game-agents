// Owner: gameplay-engineer (T-023). GDD 3.2 kerbs and GDD 4.2 R-SIDE-4: the car cannot leave the road.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

@Suite struct DrivingKerbTests {
    let tuning: CoreTuning
    init() throws { tuning = try emptyRoadTuning() }

    /// Half the carriageway of the default `StraightRoad` (3 lanes of 3.65 m).
    let edge = 3 * 3.65 / 2

    @Test func pavements_are_not_drivable_in_the_tuning() {
        #expect(tuning.world.kerbs.pavementDrivable == false)
    }

    @Test func the_kerb_stops_a_car_driving_at_it() throws {
        var sim = try runningSim(tuning: tuning)
        sim.placePlayer(Pose(position: Vec3(3.65, 0, -500), yaw: -0.2), speedMps: 15)   // veering right
        let width = sim.state.player.size.y
        var widest = 0.0
        var events: [GameEvent] = []
        for _ in 0..<(60 * 4) {
            events += sim.tick(.neutral)
            let p = sim.state.player.pose
            let right = DMath.right(yaw: p.yaw)
            widest = max(widest, p.position.x + right.x * width / 2 + abs(DMath.forward(yaw: p.yaw).x) * sim.state.player.size.x / 2)
        }
        #expect(widest <= edge + RoadEdges.toleranceMetres + 0.1)
        let barrier = events.contacts.filter { $0.other == .barrier }
        #expect(barrier.count == 1)                          // one contact, not one per tick
        #expect(barrier.first.map { $0.relativeSpeedMps > 0 && $0.relativeSpeedMps < 15 } == true)
    }

    @Test func a_kerb_contact_breaks_the_chain_and_clean_stretch() throws {
        var sim = try runningSim(tuning: tuning)
        sim.state.score.chain = 3
        sim.state.score.chainSecondsLeft = 10          // a live chain window (T-026 expires a chain with none)
        sim.state.score.cleanStretchMetres = 120
        sim.placePlayer(Pose(position: Vec3(4.0, 0, -500), yaw: -0.3), speedMps: 12)
        // The stretch restarts from 0 at the contact (T-026: it grows again as the car keeps driving clean).
        var events: [GameEvent] = []
        for _ in 0..<120 where !events.contains(.chainBroken(length: 3)) { events += sim.tick(.neutral) }
        #expect(events.contains(.chainBroken(length: 3)))
        #expect(sim.state.score.cleanStretchMetres == 0)
    }

    @Test func driving_into_the_end_of_the_road_stops_the_car() throws {
        // Free Roam has no finish line (T-026), so the car meets the end of the road, not the finish.
        var sim = try runningSim(road: StraightRoad(lengthMetres: 300), setup: driveSetup(mode: .freeRoam), tuning: tuning)
        sim.placePlayer(Pose(position: Vec3(0, 0, -250), yaw: 0), speedMps: 10)
        sim.tick(.neutral, count: 60 * 10)
        #expect(sim.state.player.speedMps == 0 || sim.state.player.speedMps < 0.01)
        #expect(sim.state.player.pose.position.z >= -300 + sim.state.player.size.x / 2 - RoadEdges.toleranceMetres - 0.1)
    }

    // MARK: r1s1 side roads (R-SIDE-4)

    /// True if any point between the block and the end of the centre line lies on another side road's drivable surface.
    func sectionBeyondBlockIsDrivable(_ graph: RoadGraph, lane: LaneRef, from drivable: Double) -> Bool {
        var d = drivable + 3
        while d < graph.geometricLength(of: lane.road) {
            if let p = graph.pose(on: lane, atDistance: d), let other = graph.locate(p.position, maxDistance: 1),
               other.lane.road != lane.road, graph.role(of: other.lane.road) == .sideRoad { return true }
            d += 5
        }
        return false
    }

    @Test func every_r1s1_side_road_blocks_the_car_at_its_drivable_length() throws {
        let graph = try loadR1S1Graph()
        let sideRoads = graph.sections.flatMap(\.roads).filter { $0.role == .sideRoad }
        #expect(sideRoads.count >= 30)
        let limit = tuning.world.sideRoads.drivableLengthMetres
        var at200 = 0
        var throughStreets: [RoadID] = []
        for road in sideRoads {
            let lane = LaneRef(road: road.id, lane: 0)
            let drivable = graph.length(of: road.id)
            #expect(drivable <= limit + 1e-9, "\(road.id)")
            // A street that is also a side road from its other end has no block in the middle: the other
            // direction's road is drivable there (a data finding for the map pipeline, see the T-023 report).
            if sectionBeyondBlockIsDrivable(graph, lane: lane, from: drivable) { throughStreets.append(road.id); continue }
            var sim = try Simulation(setup: driveSetup(section: "r1s1"), tuning: tuning, road: graph)
            let start = try #require(graph.pose(on: lane, atDistance: 2))
            sim.tick(.neutral, count: 60 * 4)              // the countdown
            sim.placePlayer(start, speedMps: 0)
            var follower = LaneFollower(graph: graph, lane: lane, cruise: 12)
            var still = 0
            for _ in 0..<(60 * 40) {
                sim.tick(follower.input(for: sim.state.player))
                still = sim.state.player.speedMps < 0.05 ? still + 1 : 0
                if still > 90 { break }
            }
            let loc = try #require(graph.locate(sim.state.player.pose.position, maxDistance: 6), "\(road.id)")
            let front = loc.distance + sim.state.player.size.x / 2
            #expect(abs(front - drivable) <= 5, "\(road.id): stopped at \(front), block at \(drivable)")
            if abs(drivable - limit) < 1e-9 { at200 += 1 }
        }
        #expect(at200 >= 20)
        // D-P19: 5 through streets is correct (complete v2 ring per OSM).
        #expect(throughStreets.count <= 5,"through streets: \(throughStreets)")
    }
}
