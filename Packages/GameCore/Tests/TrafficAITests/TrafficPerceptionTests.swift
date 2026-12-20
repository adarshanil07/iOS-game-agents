// Owner: gameplay-engineer (T-072 review). Seeing across road joints: shift, lane gaps, and the player standing, creeping or reversing at a joint.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

/// Uses `JointRoad` (TrafficJointRulesTests): road "a" (3 lanes, 100 m) carries on to "b" (2 lanes, 100 m); "side" leaves at a's end.
@Suite struct TrafficPerceptionTests {
    func lane(_ road: RoadID, _ n: Int) -> LaneRef { LaneRef(road: road, lane: n) }

    var road: JointRoad {
        var r = JointRoad()
        r.successorTable[lane("a", 0)] = [lane("b", 0)]
        r.successorTable[lane("a", 1)] = [lane("b", 0)]
        r.successorTable[lane("a", 2)] = [lane("b", 1)]
        return r
    }

    func world(_ road: JointRoad) -> WorldTick {
        let p = testPlayer()
        return WorldTick(tick: 0, dt: TickRate.standard.dt, mode: .timeTrial, clock: GameClock(weekday: 2, secondsSinceMidnight: 50_400),
                         road: road, player: p, previousPlayer: p, view: ViewCone(apex: p.pose.position, yaw: 0, halfAngleRadians: 0.6, rangeMetres: 400),
                         signals: [])
    }

    /// A director with roads a, b, side known (slots 0, 1, 2) and its joint table filled.
    func director(_ r: JointRoad) throws -> (TrafficDirector, TrafficDirector.Config) {
        var d = try TrafficDirector(tuning: realTrafficTuning { $0.laneChange.chancePer10Seconds = 0 }, mphToMps: mphToMps)
        for id in ["a", "b", "side"] { _ = d.slotOf(RoadID(id)) }
        d.ensureJoints(world(r))
        return (d, d.config!)
    }

    func car(road id: RoadID = "a", lane: Int, at distance: Double, speed: Double, id n: UInt32 = 1) -> TrafficCar {
        var c = TrafficCar(state: VehicleState(id: VehicleID(n), kind: .traffic(type: "hatchback"),
                                               pose: Pose(position: Vec3(0, 0, -distance), yaw: 0), speedMps: speed, steerAngle: 0,
                                               lane: LaneRef(road: id, lane: lane), indicator: .none, lights: [], spinning: false,
                                               size: Vec3(4, 1.8, 1.5)), road: id, lane: lane, distance: distance, jitter: 0)
        c.roadSlot = ["a": 0, "b": 1, "side": 2][id] ?? 0
        return c
    }

    func player(road id: RoadID = "b", lane: Int = 1, at distance: Double, speed: Double) -> TrafficObstacle {
        TrafficObstacle(road: id, roadSlot: ["a": 0, "b": 1, "side": 2][id] ?? 0, lane: lane, otherLane: nil, distance: distance, length: 4, speed: speed, isPlayer: true)
    }

    /// Runs the car's own speed rules and movement for `seconds`, with the player moved by `playerSpeed` each tick. Returns the smallest bumper gap
    /// (on one distance scale: road b's distances plus 100) and the car's speed at the end.
    func drive(_ d: inout TrafficDirector, _ config: TrafficDirector.Config, _ r: JointRoad, playerAt: Double, playerSpeed: Double, seconds: Double)
        -> (smallestGap: Double, endSpeed: Double, travelled: Double) {
        let w = world(r)
        let dt = w.dt
        var p = playerAt
        var smallest = Double.infinity
        let start = d.cars[0].road == "a" ? d.cars[0].distance : d.cars[0].distance + 100
        for _ in 0..<Int(seconds / dt) {
            p += playerSpeed * dt
            d.obstacles = [player(at: p, speed: playerSpeed)]
            d.updateSpeeds(w, config: config, dt: dt)
            d.move(w, config: config, dt: dt)
            let c = d.cars[0]
            let at = c.road == "a" ? c.distance : c.distance + 100
            smallest = min(smallest, (p + 100 - 2) - (at + 2))
        }
        let c = d.cars[0]
        return (smallest, c.state.speedMps, (c.road == "a" ? c.distance : c.distance + 100) - start)
    }

    @Test("T-072 review: traffic stops short of a stationary player just past the joint, without hitting it")
    func stationaryPlayerAtJoint() throws {
        let r = road
        var (d, config) = try director(r)
        d.cars = [car(lane: 2, at: 40, speed: 20)]
        let result = drive(&d, config, r, playerAt: 20, playerSpeed: 0, seconds: 30)
        #expect(result.smallestGap > 0, "gap \(result.smallestGap)")
        #expect(result.endSpeed < 0.1)
        #expect(result.smallestGap >= config.tuning.following.minGapMetres - 0.5)
    }

    @Test("T-072 review: a creeping player at the joint is followed; traffic neither hits it nor stays stuck once it moves away")
    func creepingPlayerAtJoint() throws {
        let r = road
        var (d, config) = try director(r)
        d.cars = [car(lane: 2, at: 40, speed: 20)]
        let result = drive(&d, config, r, playerAt: 20, playerSpeed: 1.5, seconds: 40)
        #expect(result.smallestGap > 0, "gap \(result.smallestGap)")
        #expect(result.travelled > 80, "the car went only \(result.travelled) m in 40 s behind a player at 1.5 m/s")
        #expect(result.endSpeed > 1, "still moving with the player: \(result.endSpeed)")
    }

    @Test("T-072 review: a player reversing towards traffic across the joint is seen: the car stands still, never drives into it")
    func reversingPlayerAtJoint() throws {
        let r = road
        var (d, config) = try director(r)
        d.cars = [car(lane: 2, at: 60, speed: 15)]
        let result = drive(&d, config, r, playerAt: 60, playerSpeed: -2, seconds: 10)
        #expect(result.endSpeed == 0)
        // The car stopped (it went forward by less than the initial gap) and did not creep on while the player came back.
        // The player starts 160 m on the shared scale and ends at 140; the car starts at 60, so it may use at most 140 - 4 - 60 m.
        let limit: Double = 140 - 4 - 60
        #expect(result.travelled < limit, "travelled \(result.travelled)")
        #expect(result.travelled.isFinite)
    }

    @Test("T-072 review: a car on a road that no lane of this one joins (side road, flyover) is ignored, for speed and for lane gaps")
    func unrelatedRoadIgnored() throws {
        let r = road
        var (d, config) = try director(r)
        let me = car(lane: 2, at: 60, speed: 20)
        d.cars = [me]
        d.obstacles = [player(road: "side", lane: 0, at: 5, speed: 0)]
        d.fillScratch()
        #expect(d.leader(ofCar: 0, in: 2) == nil)
        #expect(d.laneIsClear(for: me, lane: 1, config: config))
        // A car in a lane of b that this lane does not carry on to (b lane 0) is not a leader of lane 2 either.
        d.cars = [me, car(road: "b", lane: 0, at: 10, speed: 0, id: 2)]
        d.obstacles = []
        d.fillScratch()
        #expect(d.leader(ofCar: 0, in: 2) == nil)
        d.cars[1] = car(road: "b", lane: 1, at: 10, speed: 0, id: 2)
        d.fillScratch()
        #expect(d.leader(ofCar: 0, in: 2) != nil)
    }

    @Test("T-072 review: shift measures cars one and two joints ahead or behind on one scale, and ignores other lanes")
    func shiftHops() throws {
        var d = try TrafficDirector(tuning: realTrafficTuning(), mphToMps: mphToMps)
        d.joints = [[JointLink(nextSlot: 1, nextLane: 0, length: 50)],
                    [JointLink(nextSlot: 2, nextLane: 1, length: 40)],
                    [JointLink(length: 30), JointLink(length: 30)]]
        #expect(d.shift(slot: 0, lane: 0, otherSlot: 0, otherLanes: (0, 0)) == 0)
        #expect(d.shift(slot: 0, lane: 0, otherSlot: 0, otherLanes: (1, 2)) == nil)
        #expect(d.shift(slot: 0, lane: 0, otherSlot: 1, otherLanes: (0, 0)) == 50)
        #expect(d.shift(slot: 0, lane: 0, otherSlot: 1, otherLanes: (1, 1)) == nil)
        #expect(d.shift(slot: 0, lane: 0, otherSlot: 1, otherLanes: (1, 0)) == 50, "the second lane of a changing car counts")
        #expect(d.shift(slot: 0, lane: 0, otherSlot: 2, otherLanes: (1, 1)) == 90, "two joints ahead")
        #expect(d.shift(slot: 0, lane: 0, otherSlot: 2, otherLanes: (0, 0)) == nil)
        #expect(d.shift(slot: 1, lane: 0, otherSlot: 0, otherLanes: (0, 0)) == -50)
        #expect(d.shift(slot: 2, lane: 1, otherSlot: 1, otherLanes: (3, 0)) == -40, "second lane found without an array")
        #expect(d.shift(slot: 2, lane: 1, otherSlot: 0, otherLanes: (0, 0)) == -90, "two joints behind")
        #expect(d.shift(slot: 2, lane: 0, otherSlot: 0, otherLanes: (0, 0)) == nil)
        #expect(d.shift(slot: 5, lane: 0, otherSlot: 0, otherLanes: (0, 0)) == nil, "unknown slot")
    }

    @Test("T-072 review: the leader search sees a car two joints ahead when the road between is shorter than the look-ahead")
    func leaderAcrossTwoJoints() throws {
        var d = try TrafficDirector(tuning: realTrafficTuning(), mphToMps: mphToMps)
        d.joints = [[JointLink(nextSlot: 1, nextLane: 0, length: 100)], [JointLink(nextSlot: 2, nextLane: 0, length: 40)], [JointLink(length: 100)]]
        d.cars = [car(lane: 0, at: 90, speed: 10), car(road: "side", lane: 0, at: 20, speed: 3, id: 2)]
        d.cars[1].roadSlot = 2
        d.fillScratch()
        let lead = try #require(d.leader(ofCar: 0, in: 0))
        // The other car is 100 + 40 + 20 = 160 m on; centres differ by 70, bumper gap 66.
        #expect(abs(lead.gap - (90 + (100 - 90) + 40 + 20 - 90 - 4)) < 1e-9)
        #expect(lead.speed == 3)
    }

    @Test("T-072 round 3: the player standing just inside the third road, behind a 34.9 m middle road, is a leader for a car 22 m/s on the first")
    func playerTwoJointsAhead() throws {
        var d = try TrafficDirector(tuning: realTrafficTuning(), mphToMps: mphToMps)
        d.joints = [[JointLink(nextSlot: 1, nextLane: 0, length: 100)], [JointLink(nextSlot: 2, nextLane: 0, length: 34.9)], [JointLink(length: 100)]]
        d.cars = [car(lane: 0, at: 80, speed: 22)]
        d.obstacles = [player(road: "side", lane: 0, at: 4, speed: 0)]
        d.fillScratch()
        let lead = try #require(d.leader(ofCar: 0, in: 0))
        // Player centre is 100 + 34.9 + 4 = 138.9 m on, car centre 80: bumper gap 58.9 - 4.
        #expect(abs(lead.gap - (138.9 - 80 - 4)) < 1e-9)
        #expect(lead.speed == 0)
    }

    @Test("T-072 round 3: a player in another lane of the middle road who runs on into the car's lane of the third road is a leader too")
    func playerProjectingTwoJointsAhead() throws {
        var d = try TrafficDirector(tuning: realTrafficTuning(), mphToMps: mphToMps)
        // Road a lane 0 -> b lane 0 -> c lane 0; road b lane 1 -> c lane 0 as well (a lane that merges).
        d.joints = [[JointLink(nextSlot: 1, nextLane: 0, length: 100)],
                    [JointLink(nextSlot: 2, nextLane: 0, length: 34.9), JointLink(nextSlot: 2, nextLane: 0, length: 34.9, nextWidth: 3.65, nextLaneCount: 1)],
                    [JointLink(length: 100)]]
        d.cars = [car(lane: 0, at: 80, speed: 22)]
        d.obstacles = [player(road: "b", lane: 1, at: 30, speed: 0)]
        d.fillScratch()
        let lead = try #require(d.leader(ofCar: 0, in: 0))
        #expect(abs(lead.gap - (100 + 30 - 80 - 4)) < 1e-9)
    }

    @Test("T-072 review: laneIsClear(braking:) asks for the other car's stopping room, not the fixed gaps")
    func brakingGapRule() throws {
        let r = road
        var (d, config) = try director(r)
        let f = config.tuning.following, lc = config.tuning.laneChange
        let me = car(lane: 1, at: 50, speed: 0)
        // Another car behind in lane 0 at 10 m/s needs minGap + 10^2 / (2 x 7) of bumper gap.
        let need = f.minGapMetres + 100 / (2 * f.maxBrakeMps2)
        func clear(gap: Double, braking: Bool) -> Bool {
            d.cars = [me, car(lane: 0, at: 50 - 4 - gap, speed: 10, id: 2)]
            return d.laneIsClear(for: me, lane: 0, config: config, braking: braking)
        }
        #expect(!clear(gap: need - 0.1, braking: true))
        #expect(clear(gap: need + 0.1, braking: true))
        #expect(need < lc.minGapBehindMetres)
        #expect(!clear(gap: need + 0.1, braking: false), "the fixed gap behind is larger")
        // A standing car ahead needs only the minimum gap while braking, the fixed gap otherwise.
        func clearAhead(gap: Double, braking: Bool) -> Bool {
            d.cars = [me, car(lane: 0, at: 50 + 4 + gap, speed: 0, id: 2)]
            return d.laneIsClear(for: me, lane: 0, config: config, braking: braking)
        }
        #expect(clearAhead(gap: f.minGapMetres + 0.1, braking: true))
        #expect(!clearAhead(gap: f.minGapMetres + 0.1, braking: false))
        #expect(!clearAhead(gap: f.minGapMetres - 0.1, braking: true))
    }
}
