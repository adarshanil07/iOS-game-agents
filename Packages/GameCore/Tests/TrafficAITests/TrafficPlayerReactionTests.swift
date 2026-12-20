// Owner: gameplay-engineer (T-072 review). A car never pulls out in front of a player who could not stop in time.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

@Suite struct TrafficPlayerReactionTests {
    let road = StraightRoad(lengthMetres: 20_000)

    func car(id: UInt32 = 1, lane: Int, at distance: Double, speed: Double) -> TrafficCar {
        TrafficCar(state: VehicleState(id: VehicleID(id), kind: .traffic(type: "hatchback"),
                                       pose: Pose(position: Vec3(0, 0, -distance), yaw: 0), speedMps: speed, steerAngle: 0,
                                       lane: LaneRef(road: road.road, lane: lane), indicator: .none, lights: [], spinning: false,
                                       size: Vec3(4, 1.8, 1.5)), road: road.road, lane: lane, distance: distance, jitter: 0)
    }

    func player(behindBy gap: Double, speed: Double, from carAt: Double = 1000) -> TrafficObstacle {
        TrafficObstacle(road: road.road, roadSlot: 0, lane: 1, otherLane: nil, distance: carAt - 4 - gap, length: 4, speed: speed, isPlayer: true)
    }

    /// The car (starting at `carSpeed`, speeding up as traffic does) pulls out at t = 0 into the lane of a player 50 mph behind it. The
    /// player brakes at the comfortable rate, but only after `reaction` seconds. `carAccel` 0 is a car that stays slow (held by its own leader). Returns the smallest bumper gap over the next 12 s.
    func smallestGap(gap: Double, carSpeed: Double, playerSpeed: Double, reaction: Double, carAccel: Double, t: TrafficTuning) -> Double {
        let dt = 0.01
        var carV = carSpeed, playerV = playerSpeed, g = gap, smallest = gap
        var time = 0.0
        while time < 12 {
            carV = min(carV + carAccel * dt, 40)
            playerV = time >= reaction ? max(0, playerV - t.following.comfortableBrakeMps2 * dt) : playerV
            g += (carV - playerV) * dt
            smallest = min(smallest, g)
            time += dt
        }
        return smallest
    }

    @Test("T-072 review: a held car (forced merge) pulls out only when a 50 mph player who brakes 1 s late would not hit it")
    func forcedMergeLeavesRoomForReaction() throws {
        let t = try realTrafficTuning()
        var director = try TrafficDirector(tuning: t, mphToMps: mphToMps)
        let config = try #require(director.config)
        let minGap = t.following.minGapMetres
        let me = car(lane: 1, at: 1000, speed: 0)
        director.cars = [me]
        var allowed = 0
        for gap in stride(from: 5.0, through: 300, by: 5.0) {
            director.obstacles = [player(behindBy: gap, speed: 50 * mphToMps)]
            guard director.laneIsClear(for: me, lane: 1, config: config, braking: true) else { continue }
            allowed += 1
            for accel in [0.0, t.following.accelMps2] {
                let worst = smallestGap(gap: gap, carSpeed: 0, playerSpeed: 50 * mphToMps, reaction: 1, carAccel: accel, t: t)
                #expect(worst >= minGap - 0.1, "gap \(gap) m allowed but the player hits the car (accel \(accel), smallest gap \(worst))")
            }
        }
        #expect(allowed > 0, "the held car must be allowed out when the player is far enough back")
    }

    @Test("T-072 review: a normal lane change in front of a 50 mph player waits until the player has room too, at several car speeds")
    func normalChangeLeavesRoomForReaction() throws {
        let t = try realTrafficTuning()
        var director = try TrafficDirector(tuning: t, mphToMps: mphToMps)
        let config = try #require(director.config)
        let minGap = t.following.minGapMetres
        for carSpeed in [8.0, 12, 16, 20] {
            let me = car(lane: 1, at: 1000, speed: carSpeed)
            director.cars = [me]
            var allowed = 0
            for gap in stride(from: 5.0, through: 300, by: 5.0) {
                director.obstacles = [player(behindBy: gap, speed: 50 * mphToMps)]
                guard director.laneIsClear(for: me, lane: 1, config: config) else { continue }
                allowed += 1
                for accel in [0.0, t.following.accelMps2] {
                    let worst = smallestGap(gap: gap, carSpeed: carSpeed, playerSpeed: 50 * mphToMps, reaction: 1, carAccel: accel, t: t)
                    #expect(worst >= minGap - 0.1, "car \(carSpeed) m/s, gap \(gap) m allowed but the player hits it (accel \(accel), smallest gap \(worst))")
                }
            }
            #expect(allowed > 0)
        }
    }

    @Test("T-072 review: police behind do not get the player's reaction room")
    func policeKeepFixedGap() throws {
        let t = try realTrafficTuning()
        var director = try TrafficDirector(tuning: t, mphToMps: mphToMps)
        let config = try #require(director.config)
        let me = car(lane: 1, at: 1000, speed: 20)
        director.cars = [me]
        var o = player(behindBy: t.laneChange.minGapBehindMetres + 1, speed: 20)
        o.isPlayer = false
        director.obstacles = [o]
        #expect(director.laneIsClear(for: me, lane: 1, config: config))
    }
}
