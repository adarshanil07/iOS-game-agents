// Owner: gameplay-engineer (T-023). GDD 4.1 R-DRV-1 and 3.3: how pedals and steering move the car.
import CoreContracts

/// Longitudinal speed, steering and heading for the player's car. Pure arithmetic on one `VehicleState`.
struct PlayerDynamics: Sendable {
    /// Seconds the brake has been held at a standstill.
    private(set) var reverseHoldSeconds = 0.0
    private(set) var reversing = false

    /// Advances the car by one tick. With `controlled` false (spinning after a crash) the pedals and wheel are ignored.
    mutating func advance(_ car: inout VehicleState, input: PlayerInput, controlled: Bool, stats: CarStats, dt: Double) {
        let throttle = controlled ? input.throttle : 0
        let brake = controlled ? input.brake : 0
        let steer = controlled ? input.steer : 0

        var speed = car.speedMps
        if reversing {
            speed = reverseSpeed(speed, throttle: throttle, brake: brake, stats: stats, dt: dt)
        } else {
            speed = forwardSpeed(speed, throttle: throttle, brake: brake, stats: stats, dt: dt)
            if speed == 0, brake > 0, throttle == 0 {
                reverseHoldSeconds += dt
                if reverseHoldSeconds >= stats.holdBrakeToReverseSeconds { reversing = true }
            } else {
                reverseHoldSeconds = 0
            }
        }
        car.speedMps = speed

        // Wheel angle chases the target at the steer rate; positive = right.
        let target = steer * stats.maxSteer(atSpeed: speed)
        let maxStep = stats.steerRateRadPerSecond * dt
        car.steerAngle += min(max(target - car.steerAngle, -maxStep), maxStep)

        // Bicycle model with the car length as wheelbase; the yaw rate is limited by tyre grip.
        // Yaw grows to the left (see Geometry.swift), so a right-hand wheel angle lowers it.
        var yawRate = -speed * DMath.tan(car.steerAngle) / stats.lengthMetres
        if abs(speed) > 1e-6 {
            let gripLimit = stats.gripG * DMath.standardGravity / abs(speed)
            yawRate = min(max(yawRate, -gripLimit), gripLimit)
        }
        car.pose.yaw = DMath.wrap(car.pose.yaw + yawRate * dt)
        let forward = DMath.forward(yaw: car.pose.yaw)
        car.pose.position.x += forward.x * speed * dt
        car.pose.position.z += forward.y * speed * dt

        car.lights.remove([.brake, .reverse])
        if brake > 0 { car.lights.insert(.brake) }
        if reversing, speed < 0 { car.lights.insert(.reverse) }
    }

    private func forwardSpeed(_ speed: Double, throttle: Double, brake: Double, stats: CarStats, dt: Double) -> Double {
        var s = speed
        if throttle > 0 {
            s += stats.accelMps2 * throttle * dt
        } else if brake == 0 {
            s -= stats.coastDecelMps2 * dt
        }
        if brake > 0 { s -= stats.brakeMps2 * brake * dt }
        return min(max(s, 0), stats.topSpeedMps)
    }

    private mutating func reverseSpeed(_ speed: Double, throttle: Double, brake: Double, stats: CarStats, dt: Double) -> Double {
        var s = speed
        if brake > 0 {
            s -= stats.accelMps2 * brake * dt
        } else {
            s += stats.brakeMps2 * dt                       // let go: roll to a stop
        }
        if throttle > 0 { s += stats.brakeMps2 * throttle * dt }
        s = min(max(s, -stats.maxReverseSpeedMps), 0)
        if s == 0, brake == 0 { reversing = false; reverseHoldSeconds = 0 }
        return s
    }

    mutating func stop() {
        reversing = false
        reverseHoldSeconds = 0
    }
}
