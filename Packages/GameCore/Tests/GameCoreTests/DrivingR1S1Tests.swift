// Owner: gameplay-engineer (T-023). The real r1s1 route through the full Simulation.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
import RoadNetwork
@testable import GameCore

@Suite struct DrivingR1S1Tests {
    let graph: RoadGraph
    init() throws { graph = try loadR1S1Graph() }

    func r1s1Setup(mode: GameMode = .timeTrial, seed: UInt64 = 1_406_001, vanSeed: UInt64? = nil) -> RunSetup {
        driveSetup(mode: mode, section: "r1s1", seed: seed, vanSeed: vanSeed)
    }

    /// Drives the whole route in the lane bot at `mph`; returns all events and the finished simulation.
    func driveRoute(_ sim: inout Simulation, mph: Double, maxSeconds: Double = 400) -> [GameEvent] {
        var bot = RouteFollower(graph: graph, cruise: mph * 0.44704)
        var events: [GameEvent] = []
        sim.tick(.neutral, count: 60 * 4)
        for _ in 0..<Int(maxSeconds * 60) where !bot.finished {
            events += sim.tick(bot.input(for: sim.state.player))
            if case .ended = sim.state.phase { break }
            if sim.state.route.distanceAlongMetres > graph.routeLengthMetres - 40 { break }      // the finish area
        }
        return events
    }

    @Test func the_lane_bot_can_drive_the_whole_route_without_leaving_the_road() throws {
        var sim = try Simulation(setup: r1s1Setup(mode: .freeRoam), tuning: emptyRoadTuning(), road: graph)
        let events = driveRoute(&sim, mph: 45)
        #expect(sim.state.route.distanceAlongMetres > graph.routeLengthMetres - 60)
        // Kerbs only touch a bot that wanders: allow a few scrapes at tight junction corners, no wrecks.
        #expect(events.contacts.filter { $0.severity == .wreck }.isEmpty)
        #expect(events.contacts.count <= 6, "contacts: \(events.contacts.map(\.severity))")
    }

    @Test func cam1_and_cam2_never_flash_the_westbound_player() throws {
        var sim = try Simulation(setup: r1s1Setup(), tuning: loadTuning(), road: graph)
        // Well over the limit all the way, so any camera that watched this carriageway would flash.
        let events = driveRoute(&sim, mph: 70)
        #expect(sim.state.route.distanceAlongMetres > 4_500)             // past both cameras' positions
        let cameras: Set<CameraID> = ["r1s1_cam1", "r1s1_cam2"]
        #expect(events.flashes.filter { cameras.contains($0) }.isEmpty)
        #expect(events.tickets.allSatisfy { ticket in
            if case .ticket(let id, _) = ticket.reason { return !cameras.contains(id) }
            return true
        })
        #expect(events.contains { if case .cameraWarning(let w) = $0 { cameras.contains(w.camera) } else { false } } == false)
    }
}
