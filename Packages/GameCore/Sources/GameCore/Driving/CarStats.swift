// Owner: gameplay-engineer (T-023, T-095). The numbers that drive one player car, in SI units.
import CoreContracts

/// A car's handling numbers (`cars.json`, `controls.json`), with ranked runs using `rankedTuning` instead.
struct CarStats: Sendable {
    var topSpeedMps: Double
    var gripG: Double
    var holdBrakeToReverseSeconds: Double
    /// The full single-track model parameters (T-095).
    var handling: HandlingParams

    init(car: CarsTuning.Car, ranked: Bool, tuning: CoreTuning) {
        let r = tuning.cars.rankedTuning
        topSpeedMps = ranked ? r.topSpeedMps : car.topSpeedMps
        gripG = ranked ? r.gripG : car.gripG
        holdBrakeToReverseSeconds = tuning.controls.reverse.holdBrakeWhenStoppedSeconds
        handling = HandlingParams(car: car, ranked: ranked, tuning: tuning)
    }
}
