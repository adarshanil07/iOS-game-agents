// Owner: gameplay-engineer. Chase camera rules from view_camera.json.
import CoreContracts
import Foundation
import Testing
@testable import GameWorld

private func loadChase() throws -> ChaseTuning.Chase {
    var url = URL(fileURLWithPath: #filePath)
    for _ in 0..<5 { url.deleteLastPathComponent() }
    return try TuningLoader(source: .directory(url.appending(path: "data/tuning"))).load(ChaseTuning.self).chase
}

@Suite struct ChaseCameraTests {
    @Test("view_camera.json chase block decodes")
    func decodes() throws {
        let c = try loadChase()
        #expect(c.distanceBehindMetres == 6.5)
        #expect(c.verticalFovDegreesAtTopSpeed > c.verticalFovDegreesAtRest)
    }

    @Test("at rest the camera sits distanceBehind and height above the car, looking lookAhead in front")
    func atRest() throws {
        let c = try loadChase()
        var rig = ChaseCameraRig(tuning: c, reduceMotion: false)
        let o = rig.update(carPosition: Vec3(10, 0, 20), carYaw: 0, speedFraction: 0, dt: 1.0 / 60)
        #expect(abs(o.position.z - (20 + c.distanceBehindMetres)) < 1e-9)   // yaw 0 faces -Z, so behind is +Z
        #expect(abs(o.position.y - c.heightMetres) < 1e-9)
        #expect(abs(o.lookAt.z - (20 - c.lookAheadMetres)) < 1e-9)
        #expect(o.fovDegrees == c.verticalFovDegreesAtRest)
    }

    @Test("top speed widens the field of view and pulls the camera back")
    func topSpeed() throws {
        let c = try loadChase()
        var rig = ChaseCameraRig(tuning: c, reduceMotion: false)
        _ = rig.update(carPosition: .zero, carYaw: 0, speedFraction: 1, dt: 1.0 / 60)
        var o = rig.update(carPosition: .zero, carYaw: 0, speedFraction: 1, dt: 5)
        #expect(abs(o.fovDegrees - c.verticalFovDegreesAtTopSpeed) < 1e-9)
        #expect(abs(o.position.z - (c.distanceBehindMetres + c.pullBackAtTopSpeedMetres)) < 1e-3)
        o = rig.update(carPosition: .zero, carYaw: 0, speedFraction: 5, dt: 1.0 / 60)   // clamped
        #expect(o.fovDegrees <= c.verticalFovDegreesAtTopSpeed)
    }

    @Test("Reduce Motion: no field-of-view change and no pull-back")
    func reduceMotion() throws {
        let c = try loadChase()
        var rig = ChaseCameraRig(tuning: c, reduceMotion: true)
        _ = rig.update(carPosition: .zero, carYaw: 0, speedFraction: 1, dt: 1.0 / 60)
        let o = rig.update(carPosition: .zero, carYaw: 0, speedFraction: 1, dt: 5)
        #expect(o.fovDegrees == c.verticalFovDegreesAtRest)
        #expect(abs(o.position.z - c.distanceBehindMetres) < 1e-3)
    }

    @Test("a sharp turn lags by at most maxYawLagDegrees (half under Reduce Motion) and then catches up")
    func yawLag() throws {
        let c = try loadChase()
        for reduced in [false, true] {
            var rig = ChaseCameraRig(tuning: c, reduceMotion: reduced)
            _ = rig.update(carPosition: .zero, carYaw: 0, speedFraction: 0, dt: 1.0 / 60)
            let turned = rig.update(carPosition: .zero, carYaw: .pi / 2, speedFraction: 0, dt: 1.0 / 60)
            // Camera heading = direction from camera to the look-at point's horizontal offset.
            let heading = atan2(-turned.lookAt.x, -turned.lookAt.z)
            let limit = c.maxYawLagDegrees * .pi / 180 * (reduced ? 0.5 : 1)
            #expect(abs(heading - .pi / 2) <= limit + 1e-9)
            #expect(abs(heading - .pi / 2) > 0.01)           // it does lag
            var last = turned
            for _ in 0..<600 { last = rig.update(carPosition: .zero, carYaw: .pi / 2, speedFraction: 0, dt: 1.0 / 60) }
            #expect(abs(atan2(-last.lookAt.x, -last.lookAt.z) - .pi / 2) < 1e-3)
        }
    }

    @Test("the follow is rigid along the road: a moving car does not drag the camera away")
    func rigidFollow() throws {
        var rig = ChaseCameraRig(tuning: try loadChase(), reduceMotion: false)
        _ = rig.update(carPosition: .zero, carYaw: 0, speedFraction: 0.5, dt: 1.0 / 60)
        var gap = 0.0
        for i in 1...300 {
            let o = rig.update(carPosition: Vec3(0, 0, -30 * Double(i) / 60), carYaw: 0, speedFraction: 0.5, dt: 1.0 / 60)
            gap = o.position.z - (-30 * Double(i) / 60)
        }
        #expect(gap > 6 && gap < 8)
    }

    @Test("blend is frame-rate independent and handles a zero spring")
    func blend() {
        let one = ChaseCameraRig.blend(dt: 0.1, seconds: 0.2)
        let two = 1 - pow(1 - ChaseCameraRig.blend(dt: 0.05, seconds: 0.2), 2)
        #expect(abs(one - two) < 1e-12)
        #expect(ChaseCameraRig.blend(dt: 0.1, seconds: 0) == 1)
    }
}
