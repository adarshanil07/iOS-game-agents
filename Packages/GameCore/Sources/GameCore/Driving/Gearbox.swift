// Owner: gameplay-engineer (T-095). A speed-driven automatic gearbox: gear and rpm for the HUD, and a short drive
// cut on each upshift. It does not decide the car's acceleration curve (that is `cars.json: accelMps2`).
import CoreContracts

struct Gearbox: Sendable {
    private let fractions: [Double]
    private let topSpeed: Double
    private let idle: Double
    private let redline: Double
    private let upshift: Double
    private let downshift: Double
    private let shiftSeconds: Double
    private let shiftDrive: Double
    private(set) var gear = 1
    private(set) var rpm = 0.0
    private var shiftLeft = 0.0

    init(params p: HandlingParams) {
        fractions = p.gearTopFractions.isEmpty ? [1] : p.gearTopFractions
        topSpeed = p.topSpeedMps
        idle = p.idleRpm; redline = p.redlineRpm; upshift = p.upshiftRpm; downshift = p.downshiftRpm
        shiftSeconds = p.shiftSeconds; shiftDrive = p.shiftDriveFraction
    }

    private func rpm(speed: Double, gear: Int) -> Double {
        let top = max(topSpeed * fractions[gear - 1], 0.1)
        return idle + min(speed / top, 1.2) * (redline - idle)
    }

    /// Advances the gearbox; returns the fraction of drive force available this step (1, or the shift cut).
    mutating func update(speed: Double, throttle: Double, dt: Double) -> Double {
        let v = max(speed, 0)
        if shiftLeft > 0 { shiftLeft = max(0, shiftLeft - dt) }
        var r = rpm(speed: v, gear: gear)
        if r > upshift, gear < fractions.count {
            gear += 1
            if throttle > 0.3 { shiftLeft = shiftSeconds }
            r = rpm(speed: v, gear: gear)
        } else if r < downshift, gear > 1 {
            gear -= 1
            r = rpm(speed: v, gear: gear)
        }
        rpm = r
        return shiftLeft > 0 ? shiftDrive : 1
    }

    mutating func reset() { gear = 1; rpm = idle; shiftLeft = 0 }
}
