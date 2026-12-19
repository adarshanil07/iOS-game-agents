// Owner: gameplay-engineer. Chase camera maths (pure, testable): `data/tuning/view_camera.json: chase`.
import CoreContracts
import Foundation

/// `view_camera.json` (the part GameWorld reads; GameCore's `ViewTuning` reads the same file for traffic spawning).
struct ChaseTuning: TuningFile {
    static let fileName = "view_camera.json"

    struct Chase: Decodable, Sendable {
        var distanceBehindMetres: Double
        var heightMetres: Double
        var lookAheadMetres: Double
        var lookAtHeightMetres: Double
        var verticalFovDegreesAtRest: Double
        var verticalFovDegreesAtTopSpeed: Double
        var positionSpringSeconds: Double
        var yawLagSeconds: Double
        var maxYawLagDegrees: Double
        var pullBackAtTopSpeedMetres: Double
        var collisionPushInMinDistanceMetres: Double
    }

    var chase: Chase
}

/// A critically-damped-ish follow camera. The rig follows the car's position rigidly (so there is no lag along
/// the road) and only the offset behind the car and the heading are smoothed.
///
/// Reduce Motion: no field-of-view change, no pull-back at speed and half the yaw lag (less swing and zoom).
struct ChaseCameraRig: Sendable {
    struct Output: Sendable {
        var position: Vec3
        var lookAt: Vec3
        var fovDegrees: Double
    }

    let tuning: ChaseTuning.Chase
    var reduceMotion: Bool
    private var yaw = 0.0
    private var offset = Vec3.zero
    private var started = false

    init(tuning: ChaseTuning.Chase, reduceMotion: Bool) {
        self.tuning = tuning
        self.reduceMotion = reduceMotion
    }

    /// Forgets the smoothed state; the next update snaps behind the car.
    mutating func reset() { started = false }

    /// - Parameters:
    ///   - speedFraction: speed over top speed, 0...1.
    ///   - dt: wall-clock frame time in seconds.
    mutating func update(carPosition: Vec3, carYaw: Double, speedFraction: Double, dt: Double) -> Output {
        let f = min(max(speedFraction.isFinite ? speedFraction : 0, 0), 1)
        let pullBack = reduceMotion ? 0 : tuning.pullBackAtTopSpeedMetres * f
        let maxLag = tuning.maxYawLagDegrees * .pi / 180 * (reduceMotion ? 0.5 : 1)
        if !started {
            yaw = carYaw
            offset = Self.behind(yaw: yaw, distance: tuning.distanceBehindMetres + pullBack, height: tuning.heightMetres)
            started = true
        } else {
            let error = Self.wrap(carYaw - yaw)
            yaw += error * Self.blend(dt: dt, seconds: tuning.yawLagSeconds)
            let remaining = Self.wrap(carYaw - yaw)
            if abs(remaining) > maxLag { yaw = carYaw - (remaining > 0 ? maxLag : -maxLag) }
            let target = Self.behind(yaw: yaw, distance: tuning.distanceBehindMetres + pullBack, height: tuning.heightMetres)
            offset += (target - offset) * Self.blend(dt: dt, seconds: tuning.positionSpringSeconds)
        }
        let ahead = Vec3(-sin(yaw), 0, -cos(yaw)) * tuning.lookAheadMetres
        let fov = reduceMotion
            ? tuning.verticalFovDegreesAtRest
            : tuning.verticalFovDegreesAtRest + (tuning.verticalFovDegreesAtTopSpeed - tuning.verticalFovDegreesAtRest) * f
        return Output(position: carPosition + offset, lookAt: carPosition + ahead + Vec3(0, tuning.lookAtHeightMetres, 0), fovDegrees: fov)
    }

    /// Fraction of the remaining gap closed this frame for a spring of `seconds` (frame-rate independent).
    static func blend(dt: Double, seconds: Double) -> Double {
        guard seconds > 1e-4 else { return 1 }
        return 1 - exp(-max(dt, 0) / seconds)
    }

    static func behind(yaw: Double, distance: Double, height: Double) -> Vec3 {
        Vec3(sin(yaw), 0, cos(yaw)) * distance + Vec3(0, height, 0)
    }

    static func wrap(_ a: Double) -> Double {
        var x = a.truncatingRemainder(dividingBy: 2 * .pi)
        if x > .pi { x -= 2 * .pi } else if x < -.pi { x += 2 * .pi }
        return x
    }
}
