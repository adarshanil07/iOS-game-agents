// Owner: platform-ui-engineer. The steering and assist choices Settings offers, read from controls.json (T-104).
import CoreContracts
import Foundation
import SwiftUI

/// `controls.json: schemes`, `steeringM2.sensitivityOptions`, `assistsSetting.options`. A separate typed view so
/// Settings does not need `ControlsTuning` to grow; the shell passes `.fallback` until it loads the file.
public struct SteeringOptions: TuningFile, Hashable {
    public static let fileName = "controls.json"
    public struct M2: Decodable, Sendable, Hashable { public var sensitivityOptions: [Double] }
    /// `controls.json: tilt`.
    public struct Tilt: Decodable, Sendable, Hashable {
        public var fullLockRollDegrees: Double
        public var deadZoneDegrees: Double
        public var smoothingSeconds: Double
        public var calibrateOnRunStart: Bool
        public init(fullLockRollDegrees: Double = 25, deadZoneDegrees: Double = 3, smoothingSeconds: Double = 0.08,
                    calibrateOnRunStart: Bool = true) {
            self.fullLockRollDegrees = fullLockRollDegrees; self.deadZoneDegrees = deadZoneDegrees
            self.smoothingSeconds = smoothingSeconds; self.calibrateOnRunStart = calibrateOnRunStart
        }
    }
    public var schemes: [String]
    public var steeringM2: M2
    public var tilt: Tilt = Tilt()
    private enum CodingKeys: String, CodingKey { case schemes, steeringM2, tilt }
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        schemes = try c.decode([String].self, forKey: .schemes)
        steeringM2 = try c.decode(M2.self, forKey: .steeringM2)
        tilt = try c.decodeIfPresent(Tilt.self, forKey: .tilt) ?? Tilt()
    }
    public var sensitivities: [Double] { steeringM2.sensitivityOptions }

    public init(schemes: [String], sensitivities: [Double]) {
        self.schemes = schemes; self.steeringM2 = M2(sensitivityOptions: sensitivities)
    }

    /// Schemes Settings offers. "tilt" is offered everywhere; where the device has no motion sensors it plays as drag.
    public static let supportedSchemes: [String] = ["dragSteer", "buttonSteer", "tilt"]
    /// True when this device reports device motion (false on the simulator and on Macs). Read once.
    public static let tiltAvailable: Bool = CoreMotionSource.deviceHasMotion
    public static let tiltUnavailableNote = "This device has no motion sensors, so Tilt steers by drag instead."
    public static func effectiveScheme(_ saved: String, tiltAvailable: Bool = SteeringOptions.tiltAvailable) -> String {
        guard supportedSchemes.contains(saved) else { return "dragSteer" }
        return saved == "tilt" && !tiltAvailable ? "dragSteer" : saved
    }

    public static let fallback = SteeringOptions(schemes: ["dragSteer", "buttonSteer", "tilt"], sensitivities: [0.8, 1.0, 1.25])

    public static func schemeName(_ id: String) -> String {
        switch id {
        case "dragSteer": "Drag"
        case "buttonSteer": "Buttons"
        case "tilt": "Tilt"
        default: id
        }
    }

    /// Words for a sensitivity: the standard 1.0 is "Standard", lower is "Relaxed", higher is "Quick".
    public static func sensitivityName(_ value: Double) -> String {
        let number = value.formatted(.number.precision(.fractionLength(0...2)))
        if value == SteeringPreset.standard.sensitivity { return "Standard (\(number)×)" }
        return value < SteeringPreset.standard.sensitivity ? "Relaxed (\(number)×)" : "Quick (\(number)×)"
    }

    public static func assistsName(_ preset: DrivingAssists.Preset) -> String {
        switch preset {
        case .casual: "Full"
        case .standard: "Some"
        case .pro: "Off"
        }
    }

    public static func graphicsName(_ quality: GraphicsQuality) -> String {
        switch quality {
        case .automatic: "Automatic"
        case .low: "Low"
        case .high: "High"
        }
    }
}

private struct SteeringOptionsKey: EnvironmentKey { static let defaultValue = SteeringOptions.fallback }

extension EnvironmentValues {
    /// The steering choices loaded from controls.json; the shell sets it, previews get `.fallback`.
    var steeringOptions: SteeringOptions {
        get { self[SteeringOptionsKey.self] }
        set { self[SteeringOptionsKey.self] = newValue }
    }
}
