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
    /// Not in the JSON yet (defaults in code).
    var body: Body?
    var barrier: Barrier?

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
        /// Drive force lost (fraction) at full wheelspin. Default 0.15.
        var wheelspinDriveLossFraction: Double?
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
        /// Handbrake brake force above `minSpeedForSlideMps` is capped at this fraction of the rear axle's grip. Default 0.6.
        var rearBrakeCapFractionOfPeak: Double?
    }
    struct Assists: Decodable, Sendable {
        var casual: Case?
        var postCrashFullAssistSeconds: Double?
        struct Case: Decodable, Sendable {
            var stabilityYawGain: Double?
            var maxRearSlipAngleDeg: Double?
            var autoCountersteer: Double?
            var counterSteerBoost: Double?
            /// Yaw moment gain of the stability assist (times stability strength and yaw inertia). Default 8.
            var stabilityMomentGain: Double?
            /// The stability assist starts when the rear slip passes this fraction of its limit. Default 0.5.
            var stabilityOnsetFraction: Double?
            /// Throttle beyond the driven axle's grip that traction control still lets through at zero strength (fraction). Default 0.6.
            var tractionAllowanceFraction: Double?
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

    struct Body: Decodable, Sendable {
        /// Wheel track as a fraction of the car's width. Default 0.85.
        var trackWidthFractionOfWidth: Double?
        /// Scales the yaw inertia of the class. Default 0.95.
        var yawInertiaScale: Double?
        /// Surface sampling points sit this fraction of the car's width either side of the centre line. Default 0.42.
        var surfaceProbeHalfTrackFractionOfWidth: Double?
    }
    struct Barrier: Decodable, Sendable {
        /// Speed kept per tick while the car is blocked against a barrier. Default 0.97.
        var blockedSpeedScrubFactor: Double?
        /// Seconds clear of a barrier before the next touch counts as a new contact. Default 0.3.
        var clearSeconds: Double?
        /// Fraction of speed lost per second while rubbing along a barrier after the first touch. Default 0.25.
        var rubDecayPerSecond: Double?
        /// Rubbing (not stopping) applies when the sine of the angle into the wall is at most this (0.35 is about 20 degrees). Default 0.35.
        var rubMaxSineOfAngle: Double?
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
