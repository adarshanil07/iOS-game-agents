// Owner: gameplay-engineer (T-095). Everything the vehicle model needs about one car, resolved once per run.
import CoreContracts

enum DriveLayout: Sendable { case fwd, rwd, awd }

/// One car's physical numbers in SI units: geometry, tyres, drive, gearbox, assists. Built from `cars.json`,
/// `controls.json`, with the code defaults of `HandlingTuning` where a key is missing.
struct HandlingParams: Sendable {
    // Chassis
    var massKg: Double
    var wheelbase: Double
    /// Centre of gravity to the front and rear axle.
    var distFront: Double
    var distRear: Double
    var cgHeight: Double
    var trackWidth: Double
    var yawInertia: Double
    var staticFrontShare: Double
    var frontShareClamp: ClosedRange<Double>
    var layout: DriveLayout
    // Tyres
    var gripG: Double
    var frontGripBias: Double
    var peakSlipFront: Double
    var peakSlipRear: Double
    var slideSlip: Double
    var slideGripFraction: Double
    var loadSensitivity: Double
    var lowSpeedBlendMps: Double
    var downforceGain: Double
    // Longitudinal
    var topSpeedMps: Double
    var accelMps2: Double
    var brakeMps2: Double
    var driveA0: Double
    var coastBase: Double
    var coastQuad: Double
    var brakeRampSeconds: Double
    var absKeepsLateral: Double
    var reverseAccelMps2: Double
    var maxReverseSpeedMps: Double
    // Weight transfer
    var pitchTau: Double
    var rollTau: Double
    // Handbrake
    var handbrakeRearGrip: Double
    var handbrakeRearBrake: Double
    var handbrakeMinSpeed: Double
    var handbrakeRecoverSeconds: Double
    var handbrakeSteerBoost: Double
    // Steering
    var steerLockRad: Double
    var lockRatePerSecond: Double
    var returnRatePerSecond: Double
    var minSteerAtSpeedRad: Double
    var lateralOverdrive: Double
    // Assists (at strength 1)
    var stabilityGain: Double
    var stabilityMomentGain: Double
    var stabilityOnsetFraction: Double
    var tractionAllowance: Double
    var wheelspinDriveLoss: Double
    var handbrakeCapFraction: Double
    var barrierScrub: Double
    var barrierRubDecayPerSecond: Double
    var barrierRubMaxSine: Double
    var barrierClearSeconds: Double
    var surfaceProbeHalfTrackFraction: Double
    var minRearSlipLimit: Double
    var autoCounterSteer: Double
    var counterSteerBoost: Double
    var postCrashAssistSeconds: Double
    // Gearbox
    var gearTopFractions: [Double]
    var idleRpm: Double
    var redlineRpm: Double
    var upshiftRpm: Double
    var downshiftRpm: Double
    var shiftSeconds: Double
    var shiftDriveFraction: Double
    // Drift rule
    var driftEnter: Double
    var driftExit: Double
    var driftMinSpeed: Double
    // Contact
    var restitutionWall: Double
    var restitutionCar: Double
    var frictionWall: Double
    var frictionCar: Double
    var controlLossSeconds: Double
    var maxYawAfterImpact: Double
    var trafficMassKg: [String: Double]

    var substeps: Int
    var deg: Double { DMath.pi / 180 }

    /// Mass for a traffic or police vehicle in a contact.
    func mass(of kind: VehicleKind, size: Vec3) -> Double {
        switch kind {
        case .traffic(let type): return trafficMassKg[type] ?? Self.estimatedMass(size)
        case .police: return trafficMassKg["saloon"] ?? 1500
        default: return Self.estimatedMass(size)
        }
    }
    static func estimatedMass(_ size: Vec3) -> Double { max(600, 125 * size.x * size.y * size.z) }

    static let defaultTrafficMass: [String: Double] = [
        "hatchback": 1150, "saloon": 1500, "estate": 1550, "suv": 1750, "smallVan": 1500, "deliveryVan": 2500,
        "blackCab": 2000, "bus": 12000, "lorry": 15000,
    ]

    init(car: CarsTuning.Car, ranked: Bool, tuning: CoreTuning) {
        let h = tuning.cars.handling
        let r = tuning.cars.rankedTuning
        let cls = h?.classDefaults?.entries[car.bodyClass ?? "hatchback"]
        let toRad = DMath.pi / 180
        massKg = car.massKg ?? 1400
        let length = car.lengthM
        wheelbase = length * (cls?.wheelbaseFractionOfLength ?? 0.62)
        staticFrontShare = cls?.staticFrontShare ?? 0.58
        // Front share of weight = (distance from CG to rear axle) / wheelbase.
        distRear = wheelbase * staticFrontShare
        distFront = wheelbase - distRear
        cgHeight = cls?.cgHeightM ?? 0.55
        trackWidth = car.widthM * (h?.body?.trackWidthFractionOfWidth ?? 0.85)
        yawInertia = massKg * (cls?.yawInertiaFactor ?? 1.0) * (h?.body?.yawInertiaScale ?? 0.95) * distFront * distRear
        let clamp = h?.weightTransfer?.frontShareClamp ?? [0.3, 0.75]
        frontShareClamp = (clamp.count == 2 ? clamp[0] : 0.3)...(clamp.count == 2 ? clamp[1] : 0.75)
        switch cls?.drive ?? "fwd" {
        case "rwd": layout = .rwd
        case "awd": layout = .awd
        default: layout = .fwd
        }
        gripG = ranked ? r.gripG : car.gripG
        frontGripBias = cls?.frontGripBias ?? 0.97
        let t = h?.tyres
        peakSlipFront = (t?.peakSlipAngleDegFront ?? 7) * toRad
        peakSlipRear = (t?.peakSlipAngleDegRear ?? 6) * toRad
        slideSlip = (t?.slideSlipAngleDeg ?? 14) * toRad
        slideGripFraction = t?.slideGripFractionOfPeak ?? 0.82
        loadSensitivity = t?.loadSensitivity ?? 0.1
        lowSpeedBlendMps = t?.lowSpeedBlendBelowMps ?? 3
        downforceGain = h?.aero?.downforceGripGainPerMpsSquared ?? 5e-5
        topSpeedMps = ranked ? r.topSpeedMps : car.topSpeedMps
        accelMps2 = ranked ? r.accelMps2 : car.accelMps2
        brakeMps2 = ranked ? r.brakeMps2 : car.brakeMps2
        let l = h?.longitudinal
        coastBase = l?.coastDecelBaseMps2 ?? car.coastDecelMps2 ?? 0.15
        coastQuad = l?.coastDecelPerMpsSquared ?? 0.0004
        brakeRampSeconds = l?.brakeRampSeconds ?? 0.15
        absKeepsLateral = l?.absKeepsLateralFraction ?? 0.4
        reverseAccelMps2 = l?.reverseAccelMps2 ?? 3
        maxReverseSpeedMps = tuning.controls.reverse.maxReverseSpeedMps
        pitchTau = h?.weightTransfer?.pitchTimeConstantSeconds ?? 0.15
        rollTau = h?.weightTransfer?.rollTimeConstantSeconds ?? 0.12
        let hb = h?.handbrake
        handbrakeRearGrip = hb?.rearGripFactor ?? 0.45
        handbrakeRearBrake = hb?.rearBrakeMps2 ?? 3
        handbrakeMinSpeed = hb?.minSpeedForSlideMps ?? 12
        handbrakeRecoverSeconds = hb?.gripRecoverSeconds ?? 0.25
        handbrakeSteerBoost = hb?.steerBoostAtSpeed ?? 3.0
        let s = tuning.controls.steeringM2
        steerLockRad = (ranked ? r.steerMaxDegLow : car.steerMaxDegLow) * toRad
        lockRatePerSecond = s?.lockFractionPerSecond ?? 7
        returnRatePerSecond = s?.returnFractionPerSecond ?? 9
        minSteerAtSpeedRad = (s?.minSteerDegreesAtSpeed ?? 0.8) * toRad
        lateralOverdrive = s?.lateralOverdrive ?? 1.15
        let casual = h?.assists?.casual
        stabilityGain = casual?.stabilityYawGain ?? 1
        stabilityMomentGain = casual?.stabilityMomentGain ?? 8
        stabilityOnsetFraction = casual?.stabilityOnsetFraction ?? 0.5
        tractionAllowance = casual?.tractionAllowanceFraction ?? 0.6
        wheelspinDriveLoss = t?.wheelspinDriveLossFraction ?? 0.15
        handbrakeCapFraction = h?.handbrake?.rearBrakeCapFractionOfPeak ?? 0.6
        barrierScrub = h?.barrier?.blockedSpeedScrubFactor ?? 0.97
        barrierRubMaxSine = h?.barrier?.rubMaxSineOfAngle ?? 0.35
        barrierRubDecayPerSecond = h?.barrier?.rubDecayPerSecond ?? 0.25
        barrierClearSeconds = h?.barrier?.clearSeconds ?? 0.3
        surfaceProbeHalfTrackFraction = h?.body?.surfaceProbeHalfTrackFractionOfWidth ?? 0.42
        minRearSlipLimit = (casual?.maxRearSlipAngleDeg ?? 12) * toRad
        autoCounterSteer = casual?.autoCountersteer ?? 0.6
        counterSteerBoost = casual?.counterSteerBoost ?? 1.5
        postCrashAssistSeconds = h?.assists?.postCrashFullAssistSeconds ?? 1
        let g = h?.gearbox
        gearTopFractions = g?.topSpeedFractionPerGear ?? [0.2, 0.36, 0.54, 0.76, 1.0]
        idleRpm = g?.idleRpm ?? 900
        redlineRpm = g?.redlineRpm ?? 6500
        upshiftRpm = g?.upshiftRpm ?? 6000
        downshiftRpm = g?.downshiftRpm ?? 2600
        shiftSeconds = g?.shiftSeconds ?? 0.12
        shiftDriveFraction = g?.shiftDriveFraction ?? 0.2
        driftEnter = (h?.drift?.enterSlipAngleDeg ?? 10) * toRad
        driftExit = (h?.drift?.exitSlipAngleDeg ?? 6) * toRad
        driftMinSpeed = h?.drift?.minSpeedMps ?? 6
        let i = tuning.cars.contact.impulseM2
        restitutionWall = i?.restitutionCarWall ?? 0.1
        restitutionCar = i?.restitutionCarCar ?? 0.2
        frictionWall = i?.frictionCarWall ?? 0.3
        frictionCar = i?.frictionCarCar ?? 0.4
        controlLossSeconds = i?.controlLossSecondsOnCrash ?? 0.6
        maxYawAfterImpact = (i?.maxYawRateAfterImpactDegPerSecond ?? 360) * toRad
        trafficMassKg = Self.defaultTrafficMass.merging(h?.trafficMassKg ?? [:]) { $1 }
        substeps = max(1, h?.physicsSubstepsPerTick ?? 4)
        driveA0 = 0
        driveA0 = Self.solveA0(self, dt: tuning.tickRate.dt)
    }

    /// Peak drive acceleration a0 so the average from 0 to 60 mph equals `accelMps2` with the gear shifts
    /// included. Bisection over a fixed-step integration: deterministic, once per run.
    static func solveA0(_ p: HandlingParams, dt: Double) -> Double {
        let target = 26.82
        func timeToSixty(_ a0: Double) -> Double {
            var gearbox = Gearbox(params: p)
            var v = 0.0, t = 0.0
            let step = dt
            while v < target, t < 60 {
                let drive = gearbox.update(speed: v, throttle: 1, dt: step)
                let x = v / p.topSpeedMps
                v += a0 * max(0, 1 - x * x) * drive * step
                t += step
            }
            return t
        }
        let wanted = target / p.accelMps2
        var lo = 0.5, hi = 40.0
        for _ in 0..<40 {
            let mid = (lo + hi) / 2
            if timeToSixty(mid) > wanted { lo = mid } else { hi = mid }
        }
        return (lo + hi) / 2
    }
}
