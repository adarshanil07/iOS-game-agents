// Owner: gameplay-engineer (T-026). Oncoming traffic on the real r1s1 route through the full Simulation.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

@Suite struct DrivingR1S1OncomingTests {
    let graph: RoadGraph
    init() throws { graph = try loadR1S1Graph() }

    /// Drives the route and returns, per tick, the oncoming candidates seen: (vehicle, player pose, player position).
    private func drive(seed: UInt64) throws -> [(vehicle: VehicleState, player: VehicleState)] {
        var sim = try Simulation(setup: driveSetup(mode: .freeRoam, section: "r1s1", seed: seed), tuning: loadTuning(), road: graph)
        var bot = RouteFollower(graph: graph, cruise: 45 * 0.44704)
        var seen: [(VehicleState, VehicleState)] = []
        sim.tick(.neutral, count: 60 * 4)
        for _ in 0..<(400 * 60) where !bot.finished {
            sim.tick(DrivingR1S1Tests.yieldingToTraffic(bot.input(for: sim.state.player), in: sim.state))
            if case .ended = sim.state.phase { break }
            if sim.state.route.distanceAlongMetres > graph.routeLengthMetres - 40 { break }
            let routeRoads = Set(graph.roadIDs.filter { graph.routeOffset(of: $0) != nil })
            for v in sim.state.vehicles where v.id != sim.state.player.id {
                if let road = v.lane?.road, !routeRoads.contains(road) { seen.append((v, sim.state.player)) }
            }
        }
        return seen
    }

    private func forward(_ v: VehicleState) -> (x: Double, z: Double) { (-DMath.sin(v.pose.yaw), -DMath.cos(v.pose.yaw)) }

    @Test func oncoming_traffic_exists_on_opposing_roads_and_drives_against_the_player() throws {
        let opposingIDs = Set(graph.roadIDs.flatMap { graph.opposingRoads(of: $0) })
        #expect(!opposingIDs.isEmpty)
        let seen = try drive(seed: 1_406_001)
        let onOpposing = seen.filter { opposingIDs.contains($0.vehicle.lane!.road) }
        #expect(onOpposing.count > 20, "no oncoming vehicles in the run")
        // Nearby oncoming cars point against the player's heading (the road can bend, so only check the close ones).
        let near = onOpposing.filter {
            let dx = $0.vehicle.pose.position.x - $0.player.pose.position.x, dz = $0.vehicle.pose.position.z - $0.player.pose.position.z
            return dx * dx + dz * dz < 60 * 60
        }
        #expect(!near.isEmpty)
        let against = near.filter { pair in
            let a = forward(pair.vehicle), b = forward(pair.player)
            return a.x * b.x + a.z * b.z < 0
        }
        #expect(Double(against.count) / Double(near.count) > 0.95, "oncoming \(against.count) of \(near.count)")
    }

    @Test func the_opposing_anchor_never_jumps_to_a_crossing_road() throws {
        // Spawn reach is 400 m ahead / 120 m behind along the road (a bend or an offset carriageway adds up to about 100 m, seen max 570 m), so a car on an opposing carriageway far from the player means the
        // anchor matched the wrong place (a crossing road).
        let opposingIDs = Set(graph.roadIDs.flatMap { graph.opposingRoads(of: $0) })
        let seen = try drive(seed: 1_406_001).filter { opposingIDs.contains($0.vehicle.lane!.road) }
        #expect(!seen.isEmpty)
        let far = seen.filter {
            let dx = $0.vehicle.pose.position.x - $0.player.pose.position.x, dz = $0.vehicle.pose.position.z - $0.player.pose.position.z
            return (dx * dx + dz * dz).squareRoot() > 650
        }
        #expect(far.isEmpty, "\(far.count) opposing-carriageway cars farther than 650 m from the player")
    }

    @Test func the_same_seed_gives_the_same_run_with_oncoming_traffic() throws {
        func fingerprint() throws -> [Int] {
            try drive(seed: 42).map { Int($0.vehicle.pose.position.x * 100) &+ Int($0.vehicle.pose.position.z * 100) &* 31 }
        }
        let a = try fingerprint(), b = try fingerprint()
        #expect(a == b)
        #expect(!a.isEmpty)
    }
}
