// Owner: platform-ui-engineer. Pure touch-to-PlayerInput logic (no SwiftUI), unit-tested.
import CoreContracts
import Foundation
import GameServices

/// Turns raw touch state into one `PlayerInput` per frame: dead zone, full lock distance and return to
/// centre come from `controls.json`. The SwiftUI layer only reports where fingers are.
public struct InputProcessor: Sendable {
    public struct Config: Sendable, Equatable {
        public var fullLockDragPoints: Double
        public var deadZonePoints: Double
        public var recentreOnRelease: Bool
        public var returnToCentreSeconds: Double
        public var autoThrottle: Bool
        /// Steering sensitivity from Settings. Read only through `clampedSensitivity`, so a bad value (a tampered
        /// save that slipped past repair, a future bug) can never reach the steer maths. It scales the touch
        /// mapping only: the `PlayerInput` sent to the simulation stays in -1...1 for every player, so it does not
        /// change ranked validity and is not part of `RunSetup`.
        public var sensitivity: Double
        /// Button steering (`controls.json: buttonSteer`): seconds to reach full lock while held, and to return.
        public var buttonRampSeconds: Double = 0.25
        public var buttonReleaseSeconds: Double = 0.12
        /// Safe sensitivity range (`controls.json: steeringM2.sensitivityRange`, shared with SaveRepair).
        public var sensitivityRange: SensitivityRange = .fallback
        public init(fullLockDragPoints: Double, deadZonePoints: Double, recentreOnRelease: Bool,
                    returnToCentreSeconds: Double, autoThrottle: Bool, sensitivity: Double = 1.0,
                    sensitivityRange: SensitivityRange = .fallback) {
            self.sensitivityRange = sensitivityRange
            self.fullLockDragPoints = fullLockDragPoints; self.deadZonePoints = deadZonePoints
            self.recentreOnRelease = recentreOnRelease; self.returnToCentreSeconds = returnToCentreSeconds
            self.autoThrottle = autoThrottle; self.sensitivity = InputProcessor.clampedSensitivity(sensitivity, range: sensitivityRange)
        }
        public init(_ t: ControlsTuning, autoThrottle: Bool, sensitivity: Double = 1.0) {
            self.init(fullLockDragPoints: t.dragSteer.fullLockDragPoints, deadZonePoints: t.dragSteer.deadZonePoints,
                      recentreOnRelease: t.dragSteer.recentreOnRelease,
                      returnToCentreSeconds: t.dragSteer.returnToCentreSeconds, autoThrottle: autoThrottle,
                      sensitivity: sensitivity, sensitivityRange: t.steeringM2?.sensitivityRange ?? .fallback)
            if let b = t.buttonSteer {
                buttonRampSeconds = b.rampToFullLockSeconds; buttonReleaseSeconds = b.releaseToCentreSeconds
            }
        }
    }

    /// The range input will ever apply, whatever the save says. Defaults mirror `controls.json` and are pinned by a test.
    public static let sensitivityRange: ClosedRange<Double> = SensitivityRange.fallback.closedRange
    public static let standardSensitivity = SensitivityRange.fallback.standard

    /// Non-finite or <= 0 becomes the range default; anything else is clamped to the range. No integer conversion.
    public static func clampedSensitivity(_ value: Double, range: SensitivityRange = .fallback) -> Double {
        range.clamp(value)
    }

    public var config: Config
    private var dragOffset: Double?     // nil = finger up
    private var steer: Double = 0       // -1...1, what is sent
    /// Button steering: -1 left, 0 none, 1 right. Used instead of `dragOffset` when non-zero.
    private var buttonDirection = 0
    private var wasButtonSteering = false   // button released and still returning to centre
    private var gas = false
    private var brake = false
    private var pendingButtons: PlayerInput.Buttons = []

    public init(config: Config) { self.config = config }

    /// Finger is down at horizontal offset `points` from where it touched (right positive).
    public mutating func drag(offsetPoints points: Double) { dragOffset = points.isNaN ? 0 : points }
    public mutating func endDrag() { dragOffset = nil }
    /// A steering button is held (-1 left, 1 right) or released (0).
    public mutating func setSteerButton(_ direction: Int) { buttonDirection = min(max(direction, -1), 1) }
    public mutating func setSensitivity(_ value: Double) { config.sensitivity = Self.clampedSensitivity(value, range: config.sensitivityRange) }
    public mutating func setGas(_ held: Bool) { gas = held }
    public mutating func setBrake(_ held: Bool) { brake = held }
    /// Edge-triggered: reported on the next `frame` only.
    public mutating func tap(_ button: PlayerInput.Buttons) { pendingButtons.formUnion(button) }
    public var isGasHeld: Bool { gas }
    public var isBrakeHeld: Bool { brake }

    /// The steer value a held drag of `points` gives, after the dead zone (0 inside it, then rescaled so
    /// the rest of the travel still reaches full lock).
    public static func steerValue(offsetPoints: Double, config: Config) -> Double {
        let mag = abs(offsetPoints)
        guard mag > config.deadZonePoints else { return 0 }
        let span = max(config.fullLockDragPoints - config.deadZonePoints, 0.0001)
        let v = min((mag - config.deadZonePoints) / span * clampedSensitivity(config.sensitivity, range: config.sensitivityRange), 1)
        return offsetPoints < 0 ? -v : v
    }

    /// Advances by `dt` seconds and returns this frame's input. NaN, negative or zero `dt` changes nothing
    /// about the steer but still reports pedals and buttons.
    public mutating func frame(dt: Double) -> PlayerInput {
        let step = dt.isFinite && dt > 0 ? dt : 0
        let buttonReleased = buttonDirection == 0 && wasButtonSteering
        wasButtonSteering = buttonDirection != 0 || (buttonReleased && steer != 0)
        if buttonDirection != 0 {
            let rate = config.buttonRampSeconds > 0 ? step / config.buttonRampSeconds : 2
            let target = Double(buttonDirection) * min(Self.clampedSensitivity(config.sensitivity, range: config.sensitivityRange), 1)
            // Move towards the target at the ramp rate (sensitivity below 1 lowers the lock the button reaches).
            if steer < target { steer = min(steer + rate, target) } else { steer = max(steer - rate, target) }
        } else if let dragOffset {
            steer = Self.steerValue(offsetPoints: dragOffset, config: config)
        } else if config.recentreOnRelease || buttonReleased {
            let seconds = buttonReleased ? config.buttonReleaseSeconds : config.returnToCentreSeconds
            if seconds <= 0 {
                steer = 0
            } else {
                // Linear return: full lock takes `seconds`.
                let delta = step / seconds
                if abs(steer) <= delta { steer = 0 } else { steer -= delta * (steer > 0 ? 1 : -1) }
            }
        }
        let throttle: Double = (gas || (config.autoThrottle && !brake)) ? 1 : 0
        let input = PlayerInput(steer: steer, throttle: throttle, brake: brake ? 1 : 0, buttons: pendingButtons)
        pendingButtons = []
        return input
    }

    /// The drag distance (points) that `steerValue` turns into `steer` (-1...1): the inverse of the drag mapping.
    /// Tilt steering feeds the processor through this so one set of dead zone, lock and recentre rules applies.
    public static func dragPoints(forSteer steer: Double, config: Config) -> Double {
        guard steer.isFinite, steer != 0 else { return 0 }
        let mag = min(abs(steer), 1)
        let span = max(config.fullLockDragPoints - config.deadZonePoints, 0.0001)
        let points = config.deadZonePoints + mag / clampedSensitivity(config.sensitivity, range: config.sensitivityRange) * span + 0.0001
        return steer < 0 ? -points : points
    }

    /// Drops every held control (pause, lost focus, run end).
    public mutating func releaseAll() {
        dragOffset = nil; buttonDirection = 0; wasButtonSteering = false; gas = false; brake = false
        pendingButtons = []; steer = 0
    }
}

// MARK: Tilt steering (T-128)

/// How the interface is turned, for working out which way "wheel roll" goes.
public enum TiltOrientation: Sendable, Equatable { case portrait, landscapeLeft, landscapeRight }

/// One device-motion reading: gravity in device axes (x right, y up the top, z out of the screen) and a
/// timestamp in seconds. Plain values so tests can feed them without CoreMotion.
public struct MotionSample: Sendable, Equatable {
    public var gravityX: Double, gravityY: Double, gravityZ: Double
    public var timestamp: Double
    public init(gravityX: Double, gravityY: Double, gravityZ: Double = 0, timestamp: Double) {
        self.gravityX = gravityX; self.gravityY = gravityY; self.gravityZ = gravityZ; self.timestamp = timestamp
    }
}

/// Where motion comes from. The real one wraps `CMMotionManager` (device only); tests and previews use a fake.
public protocol MotionSource: Sendable {
    var isAvailable: Bool { get }
    /// Readings while the stream is being consumed; ends (and stops the sensor) when the consumer is cancelled.
    func samples() -> AsyncStream<MotionSample>
}

/// Turns motion readings into a steer value: roll like a steering wheel, zeroed at run start, with a dead zone,
/// sensitivity (divides the full-lock angle) and exponential smoothing. Pure and deterministic.
public struct TiltSteering: Sendable, Equatable {
    public struct Config: Sendable, Equatable {
        public var fullLockDegrees: Double
        public var deadZoneDegrees: Double
        public var smoothingSeconds: Double
        public var sensitivity: Double
        public var sensitivityRange: SensitivityRange = .fallback
        public init(fullLockDegrees: Double = 25, deadZoneDegrees: Double = 3, smoothingSeconds: Double = 0.08,
                    sensitivity: Double = 1) {
            self.fullLockDegrees = fullLockDegrees; self.deadZoneDegrees = deadZoneDegrees
            self.smoothingSeconds = smoothingSeconds; self.sensitivity = sensitivity
        }
    }

    public var config: Config
    private var centre: Double?        // roll (radians) taken as straight ahead; nil until calibrated
    private var lastTime: Double?
    private var smoothed = 0.0
    private var orientation: TiltOrientation?

    public init(config: Config = Config()) { self.config = config }

    /// Roll of the device as a wheel seen by the player, radians, clockwise positive.
    public static func roll(of s: MotionSample, orientation: TiltOrientation) -> Double {
        let (x, y): (Double, Double)
        switch orientation {
        case .portrait: (x, y) = (s.gravityX, s.gravityY)
        case .landscapeLeft: (x, y) = (-s.gravityY, s.gravityX)
        case .landscapeRight: (x, y) = (s.gravityY, -s.gravityX)
        }
        return atan2(x, -y)
    }

    /// Forget the centre: the next reading becomes straight ahead (run start, resume, orientation change).
    public mutating func recalibrate() { centre = nil; lastTime = nil; smoothed = 0 }
    public var isCalibrated: Bool { centre != nil }

    /// The steer (-1...1) after this reading. The first reading after `recalibrate` gives 0.
    public mutating func update(_ sample: MotionSample, orientation: TiltOrientation) -> Double {
        guard sample.gravityX.isFinite, sample.gravityY.isFinite, sample.timestamp.isFinite else { return smoothed }
        if let o = self.orientation, o != orientation { recalibrate() }
        self.orientation = orientation
        let roll = Self.roll(of: sample, orientation: orientation)
        guard let centre else {
            self.centre = roll; lastTime = sample.timestamp; smoothed = 0
            return 0
        }
        var delta = roll - centre
        delta = atan2(sin(delta), cos(delta))      // wrap to +-pi
        let degrees = abs(delta) * 180 / .pi
        let sens = InputProcessor.clampedSensitivity(config.sensitivity, range: config.sensitivityRange)
        let lock = max(config.fullLockDegrees / sens, config.deadZoneDegrees + 0.0001)
        var target = 0.0
        if degrees > config.deadZoneDegrees {
            target = min((degrees - config.deadZoneDegrees) / (lock - config.deadZoneDegrees), 1)
            if delta < 0 { target = -target }
        }
        let dt = max(sample.timestamp - (lastTime ?? sample.timestamp), 0)
        lastTime = sample.timestamp
        if config.smoothingSeconds > 0, dt > 0 {
            smoothed += (target - smoothed) * (1 - exp(-dt / config.smoothingSeconds))
        } else if config.smoothingSeconds <= 0 {
            smoothed = target
        }
        return min(max(smoothed, -1), 1)
    }
}
