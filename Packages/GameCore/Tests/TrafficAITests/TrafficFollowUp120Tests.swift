// Owner: gameplay-engineer (T-120). Spawn rules from the T-101 review: RNG cost of a rejected spawn, joint blocks both ways,
// the escape pose never pops in view, and the dead-lane share comes from tuning.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

@Suite struct TrafficFollowUp120Tests {
    let joint = TrafficV2JointTests()
    let perception = TrafficPerceptionTests()

    @Test("T-120b: a spawn attempt that gets as far as drawing costs the same number of draws whether it is accepted or rejected")
    func rejectedSpawnCostsTheSameDraws() throws {
        let tuning = try realTrafficTuning { $0.noLaneChanges() }
        // Everything is outside the view in `accepting` (an attempt can be accepted) and inside it in `rejecting` (every attempt is dropped).
        var accepting = try Harness(tuning: tuning, viewRange: 100)
        var rejecting = try Harness(tuning: tuning, viewRange: 100_000, viewHalfAngle: .pi)
        var acceptedDraws: [Int] = [], rejectedDraws: [Int] = []
        var accepted = 0
        for _ in 0..<600 {
            let before = accepting.director.cars.count
            let n = accepting.spawnDraws()
            if accepting.director.cars.count > before { accepted += 1; acceptedDraws.append(n) }
            rejectedDraws.append(rejecting.spawnDraws())
        }
        try #require(accepted > 0, "the accepting run never spawned")
        #expect(rejecting.director.cars.isEmpty)
        let perAttempt = try #require(rejectedDraws.first { $0 > 0 })
        #expect(perAttempt > 0)
        #expect(acceptedDraws.allSatisfy { $0 == perAttempt }, "accepted \(acceptedDraws) vs rejected \(perAttempt)")
        #expect(rejectedDraws.filter { $0 > 0 }.allSatisfy { $0 == perAttempt }, "rejected \(Set(rejectedDraws))")
    }

    @Test("T-120: a new car at the end of road a has no room in front of a car just inside road b (joint block, reverse direction)")
    func spawnRoomSeesAcrossTheJointForwards() throws {
        let (d0, config, _, _) = try joint.setup()
        var d = d0
        var ahead = perception.car(road: "b", lane: 0, at: 3, speed: 20)
        ahead.state.id = VehicleID(1)
        d.cars = [ahead]
        let newcomer = perception.car(road: "a", lane: 0, at: 98, speed: 0, id: 2)
        #expect(!d.hasRoom(at: newcomer, speed: 20, config: config), "98 m on a is 5 m behind a car at 3 m on b")
        let far = perception.car(road: "a", lane: 0, at: 10, speed: 0, id: 3)
        #expect(d.hasRoom(at: far, speed: 20, config: config))
        let otherLane = perception.car(road: "a", lane: 2, at: 98, speed: 0, id: 4)
        #expect(d.hasRoom(at: otherLane, speed: 20, config: config), "a's lane 2 does not feed b's lane 0")
    }

    @Test("T-120: the dead-lane share is read from flowM2.deadLaneSpawnFraction")
    func deadLaneShareComesFromTuning() throws {
        let (d, config, _, _) = try joint.setup()
        var dying = perception.car(lane: 1, at: 95, speed: 20)
        d.refreshJoint(&dying, perception.world(perception.road))
        let zone = d.dropZone(of: dying, config: config)
        // A car whose road end lies 0.6 of the zone away: inside at fraction 0.75, outside at 0.25.
        dying.distance = 100 - dying.length / 2 - 0.6 * zone
        for (fraction, expected) in [(0.25, false), (0.75, true)] {
            var c = config
            c.tuning.flowM2.deadLaneSpawnFraction = fraction
            #expect(d.startsInDeadLane(dying, roadLength: 100, config: c) == expected, "fraction \(fraction)")
        }
        // Compared with the value parsed straight from data/tuning/traffic.json, not a literal.
        let raw = try JSONSerialization.jsonObject(with: Data(contentsOf: trafficTuningDirectory.appending(path: "traffic.json"))) as? [String: Any]
        let flow = try #require(raw?["flowM2"] as? [String: Any])
        let fromFile = try #require(flow["deadLaneSpawnFraction"] as? Double)
        #expect(config.tuning.flowM2.deadLaneSpawnFraction == fromFile)
    }
}
