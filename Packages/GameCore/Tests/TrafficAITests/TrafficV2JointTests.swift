// Owner: gameplay-engineer (T-101). Traffic on the v2 roads: spawns respect cars across a road joint and the drop zone of an
// ending lane, and lane-ending traffic merges before the road (and its taper) runs out.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

/// Uses `JointRoad` (TrafficJointRulesTests): "a" (3 lanes, 100 m) carries on to "b" (2 lanes); a's lane 1 ends (it shares b's lane 0 with lane 0).
@Suite struct TrafficV2JointTests {
    func lane(_ road: RoadID, _ n: Int) -> LaneRef { LaneRef(road: road, lane: n) }
    let perception = TrafficPerceptionTests()

    func setup(chance: Double = 0) throws -> (TrafficDirector, TrafficDirector.Config, JointRoad, WorldTick) {
        let r = perception.road
        var d = try TrafficDirector(tuning: realTrafficTuning { $0.laneChange.chancePer10Seconds = chance }, mphToMps: mphToMps)
        let w = perception.world(r)
        for id in ["a", "b", "side"] { _ = d.slotOf(RoadID(id)) }
        d.ensureJoints(w)
        return (d, d.config!, r, w)
    }

    @Test("T-101: a new car on road b has no room beside a car at the end of road a in the same lane (a joint is no gap)")
    func spawnRoomSeesAcrossTheJoint() throws {
        let (d0, config, _, _) = try setup()
        var d = d0
        var near = perception.car(road: "a", lane: 0, at: 98, speed: 20)
        near.state.id = VehicleID(1)
        d.cars = [near]
        let newcomer = perception.car(road: "b", lane: 0, at: 3, speed: 0, id: 2)
        #expect(!d.hasRoom(at: newcomer, speed: 20, config: config), "3 m into b is 5 m ahead of a car at 98 m on a")
        let far = perception.car(road: "b", lane: 0, at: 90, speed: 0, id: 3)
        #expect(d.hasRoom(at: far, speed: 20, config: config), "90 m into b is far enough ahead of it")
        let otherLane = perception.car(road: "b", lane: 1, at: 3, speed: 0, id: 4)
        #expect(d.hasRoom(at: otherLane, speed: 20, config: config), "a car in the lane a's lane 0 does not feed is not in the way")
    }

    @Test("T-101: no car spawns in a lane that ends once it is inside its drop zone; the lane that lasts is fine")
    func noSpawnInADyingLane() throws {
        let (d, config, _, _) = try setup()
        var dying = perception.car(lane: 1, at: 95, speed: 20)
        d.refreshJoint(&dying, perception.world(perception.road))
        var lasting = perception.car(lane: 0, at: 95, speed: 20, id: 2)
        d.refreshJoint(&lasting, perception.world(perception.road))
        #expect(dying.laneEnds && !lasting.laneEnds)
        #expect(d.startsInDeadLane(dying, roadLength: 100, config: config))
        #expect(!d.startsInDeadLane(lasting, roadLength: 100, config: config))
        var early = dying
        early.distance = 100 - d.dropZone(of: early, config: config) - early.length / 2 - 10
        #expect(!d.startsInDeadLane(early, roadLength: 100, config: config), "well before the drop zone it can spawn")
    }

    @Test("T-101: a car easing out a joint offset waits while the player is beside it on the side it moves towards, and not otherwise")
    func jointEaseWaitsForAPlayerBeside() throws {
        var car = perception.car(lane: 0, at: 50, speed: 5)
        car.state.size = Vec3(10, 2.55, 3.8)
        car.joinOffset = 1.2            // right of the lane centre, so it eases left
        car.joinProgress = 0.3
        let yaw = car.state.pose.yaw
        func player(along: Double, right: Double) -> VehicleState {
            var p = car.state
            p.size = Vec3(3.9, 1.75, 1.5)
            p.pose.position.x += -along * DMath.sin(yaw) + right * DMath.cos(yaw)
            p.pose.position.z += -along * DMath.cos(yaw) - right * DMath.sin(yaw)
            return p
        }
        #expect(TrafficDirector.playerBeside(car, player(along: 2, right: -2.3)), "alongside, on the side it eases towards")
        #expect(!TrafficDirector.playerBeside(car, player(along: 2, right: 2.3)), "alongside on the other side: easing moves away")
        #expect(!TrafficDirector.playerBeside(car, player(along: 30, right: -2.3)), "well ahead")
        #expect(!TrafficDirector.playerBeside(car, player(along: 2, right: -9)), "a lane or more away")
    }

    @Test("T-101: traffic in the lane that ends moves over before the road runs out, on all of several starting speeds")
    func endingLaneMergesBeforeTheTaper() throws {
        for speed in [8.0, 14.0, 20.0] {
            var (d, config, r, w) = try setup()
            var c = perception.car(lane: 1, at: 100 - 6 * speed - 60, speed: speed)
            d.refreshJoint(&c, w)
            d.cars = [c]
            var mergedAt: Double?
            for _ in 0..<Int(40 / w.dt) {
                d.obstacles = []
                d.updateSpeeds(w, config: config, dt: w.dt)
                d.move(w, config: config, dt: w.dt)
                d.moveOutOfEndingLanes(w, config: config)
                guard d.cars[0].road == "a" else { break }
                if d.cars[0].lane == 0 { mergedAt = d.cars[0].distance; break }
            }
            _ = r
            let at = try #require(mergedAt, "the car never moved over at \(speed) m/s")
            #expect(at < 100 - d.cars[0].length, "moved over only at \(at) m of 100 (speed \(speed))")
        }
    }
}
