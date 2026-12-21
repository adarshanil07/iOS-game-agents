// Owner: platform-ui-engineer. The steering and assist choices Settings offers, read from controls.json (T-104).
import CoreContracts
import Foundation
import SwiftUI

/// `controls.json: schemes`, `steeringM2.sensitivityOptions`, `assistsSetting.options`. A separate typed view so
/// Settings does not need `ControlsTuning` to grow; the shell passes `.fallback` until it loads the file.
public struct SteeringOptions: TuningFile, Hashable {
    public static let fileName = "controls.json"
    public struct M2: Decodable, Sendable, Hashable { public var sensitivityOptions: [Double] }
    public var schemes: [String]
    public var steeringM2: M2
    public var sensitivities: [Double] { steeringM2.sensitivityOptions }

    public init(schemes: [String], sensitivities: [Double]) {
        self.schemes = schemes; self.steeringM2 = M2(sensitivityOptions: sensitivities)
    }

    /// Mirrors controls.json today (a test pins it); used when the file was not loaded.
    /// Schemes the run controls implement. "tilt" is in the tuning and the save but has no controls yet
    /// (needs CoreMotion), so Settings does not offer it and a saved "tilt" plays as drag steering.
    public static let supportedSchemes: [String] = ["dragSteer", "buttonSteer"]
    public static func effectiveScheme(_ saved: String) -> String { supportedSchemes.contains(saved) ? saved : "dragSteer" }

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
