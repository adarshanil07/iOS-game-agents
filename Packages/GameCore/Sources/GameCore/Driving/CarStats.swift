// Owner: gameplay-engineer (T-023). The numbers that drive one player car, in SI units.
import CoreContracts

/// A car's handling numbers (`cars.json`, `controls.json`), with ranked runs using `rankedTuning` instead.
struct CarStats: Sendable {
    var topSpeedMps: Double
    var accelMps2: Double
    var brakeMps2: Double
    var coastDecelMps2: Double
    var gripG: Double
    var lengthMetres: Double
    var steerAtStandstillRad: Double
    var steerAtTopSpeedRad: Double
    var steerRateRadPerSecond: Double
    var holdBrakeToReverseSeconds: Double
    var maxReverseSpeedMps: Double

    init(car: CarsTuning.Car, ranked: Bool, tuning: CoreTuning) {
        let r = tuning.cars.rankedTuning
        topSpeedMps = ranked ? r.topSpeedMps : car.topSpeedMps
        accelMps2 = ranked ? r.accelMps2 : car.accelMps2
        brakeMps2 = ranked ? r.brakeMps2 : car.brakeMps2
        gripG = ranked ? r.gripG : car.gripG
        coastDecelMps2 = car.coastDecelMps2 ?? 0
        lengthMetres = car.lengthM
        let toRad = DMath.pi / 180
        steerAtStandstillRad = (ranked ? r.steerMaxDegLow : car.steerMaxDegLow) * toRad
        steerAtTopSpeedRad = tuning.controls.steering.maxSteerDegreesAtTopSpeed * toRad
        steerRateRadPerSecond = tuning.controls.steering.steerRateDegreesPerSecond * toRad
        holdBrakeToReverseSeconds = tuning.controls.reverse.holdBrakeWhenStoppedSeconds
        maxReverseSpeedMps = tuning.controls.reverse.maxReverseSpeedMps
    }

    /// Largest front-wheel angle at `speed`: linear from standstill to top speed (GDD 3.3).
    func maxSteer(atSpeed speed: Double) -> Double {
        let fraction = min(abs(speed) / topSpeedMps, 1)
        return steerAtStandstillRad + (steerAtTopSpeedRad - steerAtStandstillRad) * fraction
    }
}
