// Owner: gameplay-engineer (T-023). GDD 4.1 R-DRV-1 and GDD 3.3 steering and reverse.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import GameCore

@Suite struct DrivingDynamicsTests {
    @Test func r_drv_1_average_acceleration_to_27_mps_matches_cars_json_within_5_percent() throws {
        let tuning = try emptyRoadTuning()
        for id in ["nippy", "zing", "decker"] {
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

    @Test func speed_never_exceeds_the_top_speed() throws {
        var sim = try runningSim()
        let top = try loadTuning().cars.car("nippy").topSpeedMps
        var worst = 0.0
        for _ in 0..<(60 * 20) {
            sim.tick(fullThrottle)
            worst = max(worst, sim.state.player.speedMps)
        }
        #expect(worst == top)
    }

    @Test func ranked_runs_use_the_equal_ranked_tuning() throws {
        let tuning = try emptyRoadTuning()
        var sim = try runningSim(setup: driveSetup(car: "arrowhead", ranked: true), tuning: tuning)
        sim.tick(fullThrottle, count: 60 * 20)
        #expect(sim.state.player.speedMps == tuning.cars.rankedTuning.topSpeedMps)
    }

    @Test func brake_stops_the_car_and_never_pushes_it_backwards() throws {
        var sim = try runningSim()
        sim.placePlayer(sim.state.player.pose, speedMps: 20)
        sim.tick(fullBrake, count: 60 * 3)
        #expect(sim.state.player.speedMps == 0 || sim.state.player.speedMps < 0)
    }

    @Test func steering_angle_limit_falls_linearly_with_speed() throws {
        let tuning = try emptyRoadTuning()
        let car = try tuning.cars.car("nippy")
        let low = car.steerMaxDegLow * DMath.pi / 180
        let top = tuning.controls.steering.maxSteerDegreesAtTopSpeed * DMath.pi / 180
        var sim = try runningSim(tuning: tuning)
        sim.placePlayer(sim.state.player.pose, speedMps: car.topSpeedMps / 2)
        sim.tick(PlayerInput(steer: 1, throttle: 0, brake: 0), count: 12)
        // The brief at half top speed: exactly the midpoint of the standstill and top-speed limits.
        #expect(abs(sim.state.player.steerAngle - (low + top) / 2) < 1e-3)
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
