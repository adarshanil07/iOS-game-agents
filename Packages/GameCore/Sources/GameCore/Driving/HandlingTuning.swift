// Owner: gameplay-engineer (T-095). Decodes `cars.json: handling` and `controls.json: steeringM2` with code defaults.
import CoreContracts

/// `cars.json: handling`. Every key is optional: a missing key falls back to the default named next to it, so an
/// older JSON still loads. Keys the designer has not written yet are listed in docs/reports/T-095-gameplay-engineer.md.
public struct HandlingTuning: Decodable, Sendable {
    var physicsSubstepsPerTick: Int?
    var longitudinal: Longitudinal?
    var weightTransfer: WeightTransfer?
    var tyres: Tyres?
    var aero: Aero?
    var handbrake: Handbrake?
    var assists: Assists?
    var classDefaults: ClassTable?
    /// Not in the JSON yet (defaults in code).
    var gearbox: Gearbox?
    var drift: Drift?
    var trafficMassKg: [String: Double]?

    struct Longitudinal: Decodable, Sendable {
        var coastDecelBaseMps2: Double?
        var coastDecelPerMpsSquared: Double?
        var brakeRampSeconds: Double?
        var absKeepsLateralFraction: Double?
        var reverseAccelMps2: Double?
    }
    struct WeightTransfer: Decodable, Sendable {
        var pitchTimeConstantSeconds: Double?
        var rollTimeConstantSeconds: Double?
        var frontShareClamp: [Double]?
    }
    struct Tyres: Decodable, Sendable {
        var peakSlipAngleDegFront: Double?
        var peakSlipAngleDegRear: Double?
        var slideSlipAngleDeg: Double?
        var slideGripFractionOfPeak: Double?
        var loadSensitivity: Double?
        var lowSpeedBlendBelowMps: Double?
    }
    struct Aero: Decodable, Sendable { var downforceGripGainPerMpsSquared: Double? }
    struct Handbrake: Decodable, Sendable {
        var rearGripFactor: Double?
        var rearBrakeMps2: Double?
        var minSpeedForSlideMps: Double?
        var gripRecoverSeconds: Double?
        /// Not in the JSON yet.
        var steerBoostAtSpeed: Double?
    }
    struct Assists: Decodable, Sendable {
        var casual: Case?
        var postCrashFullAssistSeconds: Double?
        struct Case: Decodable, Sendable {
            var stabilityYawGain: Double?
            var maxRearSlipAngleDeg: Double?
            var autoCountersteer: Double?
            var counterSteerBoost: Double?
        }
    }
    /// Class name to defaults; entries that are not objects (the `_note` string) are skipped.
    struct ClassTable: Decodable, Sendable {
        var entries: [String: ClassDefaults] = [:]
        init(from decoder: any Decoder) throws {
            let c = try decoder.singleValueContainer()
            let raw = try c.decode([String: Lossy].self)
            for key in raw.keys.sorted() { if let v = raw[key]?.value { entries[key] = v } }
        }
        struct Lossy: Decodable, Sendable {
            var value: ClassDefaults?
            init(from decoder: any Decoder) throws { value = try? ClassDefaults(from: decoder) }
        }
    }
    struct ClassDefaults: Decodable, Sendable {
        var drive: String?
        var staticFrontShare: Double?
        var cgHeightM: Double?
        var wheelbaseFractionOfLength: Double?
        var frontGripBias: Double?
        var yawInertiaFactor: Double?
    }
    /// Engine speed shown on the HUD and gear shifts. Speed fractions are of the car's top speed.
    struct Gearbox: Decodable, Sendable {
        var topSpeedFractionPerGear: [Double]?
        var idleRpm: Double?
        var redlineRpm: Double?
        var upshiftRpm: Double?
        var downshiftRpm: Double?
        var shiftSeconds: Double?
        var shiftDriveFraction: Double?
    }
    struct Drift: Decodable, Sendable {
        var enterSlipAngleDeg: Double?
        var exitSlipAngleDeg: Double?
        var minSpeedMps: Double?
    }
}

/// `cars.json: contact.impulseM2`.
public struct ImpulseTuning: Decodable, Sendable {
    var restitutionCarCar: Double?
    var restitutionCarWall: Double?
    var frictionCarCar: Double?
    var frictionCarWall: Double?
    var controlLossSecondsOnCrash: Double?
    var maxYawRateAfterImpactDegPerSecond: Double?
    public init() {}
}

/// `controls.json: steeringM2`.
public struct SteeringM2Tuning: Decodable, Sendable {
    var inputCurveExponent: Double?
    var lockFractionPerSecond: Double?
    var returnFractionPerSecond: Double?
    var minSteerDegreesAtSpeed: Double?
    var lateralOverdrive: Double?
    public init() {}
}
