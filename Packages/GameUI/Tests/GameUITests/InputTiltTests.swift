import CoreContracts
import Foundation
import Testing
@testable import GameUI

/// A scripted motion source for tests; no CoreMotion.
struct FakeMotion: MotionSource {
    var isAvailable = true
    var script: [MotionSample] = []
    func samples() -> AsyncStream<MotionSample> {
        let items = script
        return AsyncStream { c in items.forEach { c.yield($0) }; c.finish() }
    }
}

@Suite struct InputTiltTests {
    /// A device held as a wheel in landscape, rolled clockwise by `degrees`.
    static func sample(_ degrees: Double, _ o: TiltOrientation, t: Double) -> MotionSample {
        let a = degrees * .pi / 180
        let (ux, uy) = (sin(a), -cos(a))                 // gravity in the screen's up/right frame
        switch o {
        case .portrait: return MotionSample(gravityX: ux, gravityY: uy, timestamp: t)
        case .landscapeLeft: return MotionSample(gravityX: uy, gravityY: -ux, timestamp: t)
        case .landscapeRight: return MotionSample(gravityX: -uy, gravityY: ux, timestamp: t)
        }
    }
    func steady(_ t: inout TiltSteering, _ deg: Double, _ o: TiltOrientation, from: Double = 1) -> Double {
        var v = 0.0
        for i in 0..<120 { v = t.update(Self.sample(deg, o, t: from + Double(i) / 60), orientation: o) }
        return v
    }
    func make(smoothing: Double = 0, sens: Double = 1) -> TiltSteering {
        TiltSteering(config: .init(fullLockDegrees: 25, deadZoneDegrees: 3, smoothingSeconds: smoothing, sensitivity: sens))
    }

    @Test func firstReadingCalibratesToCentre() {
        var t = make()
        #expect(!t.isCalibrated)
        #expect(t.update(Self.sample(40, .landscapeLeft, t: 0), orientation: .landscapeLeft) == 0)
        #expect(t.isCalibrated)
        #expect(steady(&t, 40, .landscapeLeft) == 0)           // held at the starting angle: straight
        t.recalibrate()
        #expect(t.update(Self.sample(10, .landscapeLeft, t: 5), orientation: .landscapeLeft) == 0)
    }

    @Test func deadZoneAndFullLock() {
        var t = make()
        _ = t.update(Self.sample(0, .landscapeLeft, t: 0), orientation: .landscapeLeft)
        #expect(steady(&t, 3, .landscapeLeft) == 0)
        #expect(steady(&t, -2.9, .landscapeLeft) == 0)
        #expect(abs(steady(&t, 14, .landscapeLeft) - 0.5) < 0.001)        // midway of 3...25
        #expect(steady(&t, 25, .landscapeLeft) > 0.999)
        #expect(steady(&t, 80, .landscapeLeft) == 1)
        #expect(steady(&t, -80, .landscapeLeft) == -1)
    }

    @Test(arguments: [TiltOrientation.landscapeLeft, .landscapeRight, .portrait])
    func clockwiseRollIsRightInEveryOrientation(o: TiltOrientation) {
        var t = make()
        _ = t.update(Self.sample(0, o, t: 0), orientation: o)
        #expect(steady(&t, 15, o) > 0.3)
        #expect(steady(&t, -15, o) < -0.3)
    }

    @Test func rawLandscapeAxesFlipBetweenLeftAndRight() {
        // The same raw reading steers opposite ways in the two landscape orientations.
        let s = MotionSample(gravityX: -1, gravityY: -0.3, timestamp: 0)
        #expect(TiltSteering.roll(of: s, orientation: .landscapeLeft) * TiltSteering.roll(of: s, orientation: .landscapeRight) < 0)
    }

    @Test func smoothingEasesTowardsTheTarget() {
        var t = make(smoothing: 0.08)
        _ = t.update(Self.sample(0, .landscapeLeft, t: 0), orientation: .landscapeLeft)
        let first = t.update(Self.sample(25, .landscapeLeft, t: 1 / 60), orientation: .landscapeLeft)
        #expect(first > 0.1 && first < 0.5)
        #expect(steady(&t, 25, .landscapeLeft, from: 1) > 0.99)
    }

    @Test func sensitivityDividesTheFullLockAngle() {
        var quick = make(sens: 1.25), relaxed = make(sens: 0.8)
        for i in [0] { _ = quick.update(Self.sample(0, .landscapeLeft, t: Double(i)), orientation: .landscapeLeft)
                       _ = relaxed.update(Self.sample(0, .landscapeLeft, t: Double(i)), orientation: .landscapeLeft) }
        #expect(steady(&quick, 20, .landscapeLeft) == 1)                  // lock at 20 degrees
        #expect(steady(&relaxed, 25, .landscapeLeft) < 0.8)               // lock at 31.25 degrees
        var wild = make(sens: .nan)                                       // clamps to standard
        _ = wild.update(Self.sample(0, .landscapeLeft, t: 0), orientation: .landscapeLeft)
        #expect(abs(steady(&wild, 14, .landscapeLeft) - 0.5) < 0.001)
    }

    @Test func changingOrientationRecalibrates() {
        var t = make()
        _ = t.update(Self.sample(0, .landscapeLeft, t: 0), orientation: .landscapeLeft)
        #expect(t.update(Self.sample(20, .landscapeRight, t: 1), orientation: .landscapeRight) == 0)
    }

    @Test func badSamplesAreIgnored() {
        var t = make()
        _ = t.update(Self.sample(0, .landscapeLeft, t: 0), orientation: .landscapeLeft)
        #expect(t.update(MotionSample(gravityX: .nan, gravityY: 0, timestamp: 1), orientation: .landscapeLeft) == 0)
    }

    @Test func dragBridgeRoundTripsThroughTheProcessor() throws {   // PlayerInput.steer is quantised to 1/127
        for sens in [0.8, 1.0, 1.25] {
            let c = InputProcessor.Config(try TestData.tuning().controls, autoThrottle: false, sensitivity: sens)
            var p = InputProcessor(config: c)
            for v in [-1.0, -0.4, -0.01, 0, 0.3, 1] {
                p.drag(offsetPoints: InputProcessor.dragPoints(forSteer: v, config: c))
                let got = p.frame(dt: 1 / 60).steer; #expect(abs(got - v) < 1.0 / 127 + 1e-9, "sens \(sens) v \(v) got \(got)")
            }
        }
    }

    @Test func fakeSourceStreamsAndMissingSensorFallsBack() async {
        let fake = FakeMotion(script: [Self.sample(0, .landscapeLeft, t: 0), Self.sample(10, .landscapeLeft, t: 1)])
        var n = 0
        for await _ in fake.samples() { n += 1 }
        #expect(n == 2)
        #expect(SteeringOptions.effectiveScheme("tilt", tiltAvailable: true) == "tilt")
        #expect(SteeringOptions.effectiveScheme("tilt", tiltAvailable: false) == "dragSteer")
        #expect(SteeringOptions.effectiveScheme("buttonSteer", tiltAvailable: false) == "buttonSteer")
        #expect(SteeringOptions.supportedSchemes.contains("tilt"))
        #expect(!SteeringOptions.tiltUnavailableNote.isEmpty)
    }

    @Test func tiltTuningDecodesFromControlsJson() throws {
        let json = #"{"schemes":["dragSteer","tilt"],"steeringM2":{"sensitivityOptions":[1]},"tilt":{"fullLockRollDegrees":25,"deadZoneDegrees":3,"smoothingSeconds":0.08,"calibrateOnRunStart":true}}"#
        let o = try JSONDecoder().decode(SteeringOptions.self, from: Data(json.utf8))
        #expect(o.tilt.fullLockRollDegrees == 25 && o.tilt.deadZoneDegrees == 3 && o.tilt.smoothingSeconds == 0.08)
        #expect(SteeringOptions.fallback.tilt == o.tilt)
    }
}

@Suite struct TiltTuningInjectionTests {
    @Test func nonDefaultTiltTuningReachesTheSteeringConfig() {
        let custom = SteeringOptions.Tilt(fullLockRollDegrees: 10, deadZoneDegrees: 1, smoothingSeconds: 0.2)
        let config = ControlsView.tiltConfig(custom, sensitivity: 1.25)
        #expect(config.fullLockDegrees == 10)
        #expect(config.deadZoneDegrees == 1)
        #expect(config.smoothingSeconds == 0.2)
        #expect(config.sensitivity == 1.25)
        #expect(config.fullLockDegrees != ControlsView.tiltConfig(SteeringOptions.fallback.tilt, sensitivity: 1).fullLockDegrees)
    }
}
