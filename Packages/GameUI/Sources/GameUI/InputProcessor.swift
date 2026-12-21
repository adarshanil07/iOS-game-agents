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
        /// Button steering (`controls.json: buttonSteer`): seconds to reach full lock while held, and to return.
        public var buttonRampSeconds: Double = 0.25
        public var buttonReleaseSeconds: Double = 0.12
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
            if let b = t.buttonSteer {
                buttonRampSeconds = b.rampToFullLockSeconds; buttonReleaseSeconds = b.releaseToCentreSeconds
            }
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
        let buttonReleased = buttonDirection == 0 && wasButtonSteering
        wasButtonSteering = buttonDirection != 0 || (buttonReleased && steer != 0)
        if buttonDirection != 0 {
            let rate = config.buttonRampSeconds > 0 ? step / config.buttonRampSeconds : 2
            let target = Double(buttonDirection) * min(Self.clampedSensitivity(config.sensitivity), 1)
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

    /// Drops every held control (pause, lost focus, run end).
    public mutating func releaseAll() {
        dragOffset = nil; buttonDirection = 0; wasButtonSteering = false; gas = false; brake = false
        pendingButtons = []; steer = 0
    }
}
