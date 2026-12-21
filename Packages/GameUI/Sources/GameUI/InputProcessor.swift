// Owner: platform-ui-engineer. Pure touch-to-PlayerInput logic (no SwiftUI), unit-tested.
import CoreContracts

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
        public init(fullLockDragPoints: Double, deadZonePoints: Double, recentreOnRelease: Bool,
                    returnToCentreSeconds: Double, autoThrottle: Bool, sensitivity: Double = 1.0) {
            self.fullLockDragPoints = fullLockDragPoints; self.deadZonePoints = deadZonePoints
            self.recentreOnRelease = recentreOnRelease; self.returnToCentreSeconds = returnToCentreSeconds
            self.autoThrottle = autoThrottle; self.sensitivity = InputProcessor.clampedSensitivity(sensitivity)
        }
        public init(_ t: ControlsTuning, autoThrottle: Bool, sensitivity: Double = 1.0) {
            self.init(fullLockDragPoints: t.dragSteer.fullLockDragPoints, deadZonePoints: t.dragSteer.deadZonePoints,
                      recentreOnRelease: t.dragSteer.recentreOnRelease,
                      returnToCentreSeconds: t.dragSteer.returnToCentreSeconds, autoThrottle: autoThrottle,
                      sensitivity: sensitivity)
        }
    }

    /// The range input will ever apply, whatever the save or tuning says.
    public static let sensitivityRange: ClosedRange<Double> = 0.5...2.0
    public static let standardSensitivity = 1.0

    /// Non-finite or <= 0 becomes 1.0; anything else is clamped to `sensitivityRange`. No integer conversion.
    public static func clampedSensitivity(_ value: Double) -> Double {
        guard value.isFinite, value > 0 else { return standardSensitivity }
        return min(max(value, sensitivityRange.lowerBound), sensitivityRange.upperBound)
    }

    public var config: Config
    private var dragOffset: Double?     // nil = finger up
    private var steer: Double = 0       // -1...1, what is sent
    private var gas = false
    private var brake = false
    private var pendingButtons: PlayerInput.Buttons = []

    public init(config: Config) { self.config = config }

    /// Finger is down at horizontal offset `points` from where it touched (right positive).
    public mutating func drag(offsetPoints points: Double) { dragOffset = points.isNaN ? 0 : points }
    public mutating func endDrag() { dragOffset = nil }
    public mutating func setSensitivity(_ value: Double) { config.sensitivity = Self.clampedSensitivity(value) }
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
        let v = min((mag - config.deadZonePoints) / span * clampedSensitivity(config.sensitivity), 1)
        return offsetPoints < 0 ? -v : v
    }

    /// Advances by `dt` seconds and returns this frame's input. NaN, negative or zero `dt` changes nothing
    /// about the steer but still reports pedals and buttons.
    public mutating func frame(dt: Double) -> PlayerInput {
        let step = dt.isFinite && dt > 0 ? dt : 0
        if let dragOffset {
            steer = Self.steerValue(offsetPoints: dragOffset, config: config)
        } else if config.recentreOnRelease {
            if config.returnToCentreSeconds <= 0 {
                steer = 0
            } else {
                // Linear return: full lock takes `returnToCentreSeconds`.
                let delta = step / config.returnToCentreSeconds
                if abs(steer) <= delta { steer = 0 } else { steer -= delta * (steer > 0 ? 1 : -1) }
            }
        }
        let throttle: Double = (gas || (config.autoThrottle && !brake)) ? 1 : 0
        let input = PlayerInput(steer: steer, throttle: throttle, brake: brake ? 1 : 0, buttons: pendingButtons)
        pendingButtons = []
        return input
    }

    /// Drops every held control (pause, lost focus, run end).
    public mutating func releaseAll() {
        dragOffset = nil; gas = false; brake = false; pendingButtons = []; steer = 0
    }
}
