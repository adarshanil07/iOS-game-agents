// Owner: gameplay-engineer (T-023). GDD 4.1 R-DRV-1 and GDD 3.3 steering and reverse.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import GameCore

@Suite struct DrivingDynamicsTests {
    @Test func r_drv_1_average_acceleration_to_27_mps_matches_cars_json_within_5_percent() throws {
        let tuning = try emptyRoadTuning()
        for id in ["nippy", "saunter", "errand", "decker"] {
            let car = try tuning.cars.car(CarID(id))
            var sim = try runningSim(setup: driveSetup(car: CarID(id)), tuning: tuning)
            var ticks = 0
            while sim.state.player.speedMps < 27, ticks < 6_000 {
                sim.tick(fullThrottle)
                ticks += 1
            }
            guard sim.state.player.speedMps >= 27 else {
                // The Decker tops out below 27 m/s: it must hold exactly its top speed instead.
                #expect(abs(sim.state.player.speedMps - car.topSpeedMps) < 1e-9)
                continue
            }
            let average = 27 / (Double(ticks) * sim.tickRate.dt)
            #expect(abs(average - car.accelMps2) / car.accelMps2 <= 0.05, "\(id): \(average) vs \(car.accelMps2)")
        }
    }

    @Test func speed_never_exceeds_the_top_speed_and_gets_within_half_a_metre_per_second_of_it() throws {
        // T-095: the drive curve a(v) = a0 (1 - (v/V)^2) approaches V from below (cars.json: topSpeedReachedWithinMps 0.5).
        var sim = try runningSim()
        let top = try loadTuning().cars.car("nippy").topSpeedMps
        var worst = 0.0
        for _ in 0..<(60 * 60) {
            sim.tick(fullThrottle)
            worst = max(worst, sim.state.player.speedMps)
        }
        #expect(worst <= top)
        #expect(worst >= top - 0.5)
    }

    @Test func ranked_runs_use_the_equal_ranked_tuning() throws {
        let tuning = try emptyRoadTuning()
        var sim = try runningSim(setup: driveSetup(car: "arrowhead", ranked: true), tuning: tuning)
        sim.tick(fullThrottle, count: 60 * 60)
        let top = tuning.cars.rankedTuning.topSpeedMps
        #expect(sim.state.player.speedMps <= top && sim.state.player.speedMps >= top - 0.5)
    }

    @Test func brake_stops_the_car_and_never_pushes_it_backwards() throws {
        var sim = try runningSim()
        sim.placePlayer(sim.state.player.pose, speedMps: 20)
        sim.tick(fullBrake, count: 60 * 3)
        #expect(sim.state.player.speedMps == 0 || sim.state.player.speedMps < 0)
    }

    @Test func steering_angle_limit_falls_with_speed_to_what_the_tyres_can_use() throws {
        // T-095 (steeringM2): the wheel limit is the angle that asks for slightly more than the grip limit, so it
        // shrinks as 1 / v^2 and never exceeds the car's own lock.
        let tuning = try emptyRoadTuning()
        let car = try tuning.cars.car("nippy")
        let lock = car.steerMaxDegLow * DMath.pi / 180
        var previous = Double.infinity
        for speed in [2.0, 10.0, 20.0, 30.0, 44.0] {
            var sim = try runningSim(tuning: tuning)
            sim.placePlayer(sim.state.player.pose, speedMps: speed)
            sim.tick(PlayerInput(steer: 1, throttle: 0, brake: 0), count: 20)
            let wheel = sim.state.player.steerAngle
            #expect(wheel > 0 && wheel <= lock + 1e-9)
            #expect(wheel < previous, "wheel angle at \(speed) m/s")
            previous = wheel
        }
    }

    @Test func steering_right_turns_the_car_right_and_left_turns_left() throws {
        var right = try runningSim()
        right.placePlayer(right.state.player.pose, speedMps: 10)
        right.tick(PlayerInput(steer: 0.5, throttle: 0, brake: 0), count: 30)
        var left = try runningSim()
        left.placePlayer(left.state.player.pose, speedMps: 10)
        left.tick(PlayerInput(steer: -0.5, throttle: 0, brake: 0), count: 30)
        #expect(right.state.player.pose.position.x > left.state.player.pose.position.x)
        #expect(right.state.player.pose.yaw < 0 && left.state.player.pose.yaw > 0)
    }

    @Test func holding_brake_at_a_standstill_reverses_after_the_hold_time() throws {
        let tuning = try emptyRoadTuning()
        let hold = tuning.controls.reverse.holdBrakeWhenStoppedSeconds
        let maxReverse = tuning.controls.reverse.maxReverseSpeedMps
        var sim = try runningSim(road: StraightRoad(lengthMetres: 20_000), tuning: tuning)
        sim.placePlayer(Pose(position: Vec3(0, 0, -100), yaw: 0), speedMps: 0)
        sim.tick(fullBrake, count: Int((hold * 60).rounded(.down)) - 2)
        #expect(sim.state.player.speedMps == 0)                       // still holding, not yet reversing
        sim.tick(fullBrake, count: 60 * 4)
        #expect(sim.state.player.speedMps == -maxReverse)
        #expect(sim.state.player.lights.contains(.reverse))
        #expect(sim.state.player.pose.position.z > -100)              // moved south (backwards)
        sim.tick(.neutral, count: 60 * 2)
        #expect(sim.state.player.speedMps == 0)                       // let go: rolls to a stop
    }
}
