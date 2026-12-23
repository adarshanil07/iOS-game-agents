// Owner: qa-engineer. M3 QA: a hand-edited, invalid sensitivityRange must fall back to the built-in range.
import CoreContracts
import Foundation
import Testing
@testable import GameServices

@Suite struct SensitivityRangeFallbackTests {
    @Test(arguments: [
        SensitivityRange(min: 2.0, max: 0.5, default: 1.0),          // inverted
        SensitivityRange(min: 0.0, max: 0.0, default: 0.0),          // degenerate, non-positive
        SensitivityRange(min: .nan, max: 2.0, default: 1.0),         // NaN
        SensitivityRange(min: -1.0, max: 2.0, default: 1.0),         // negative
        SensitivityRange(min: 0.5, max: 2.0, default: 5.0),          // default outside
    ])
    func invalidRangeClampsLikeFallback(_ bad: SensitivityRange) {
        #expect(!bad.isValid)
        for v in [0.01, 0.5, 1.0, 1.7, 1000.0, -3.0, .nan, .infinity] {
            #expect(bad.clamp(v) == SensitivityRange.fallback.clamp(v))
        }
    }

    @Test func minEqualsMaxIsValidAndPinsEveryValue() {
        let pinned = SensitivityRange(min: 1.0, max: 1.0, default: 1.0)
        #expect(pinned.isValid && pinned.clamp(5) == 1.0 && pinned.clamp(0.1) == 1.0)
    }

    @Test(arguments: [SensitivityRange(min: 2.0, max: 0.5, default: 1.0), SensitivityRange(min: .nan, max: 2, default: 1)])
    func saveRepairWithInvalidRangeUsesFallbackClamp(_ bad: SensitivityRange) {
        var limits = SaveLimits(maxCoins: 1_000_000, maxXP: 1_000_000, knownCars: ["nippy"], minimumSecondsBySection: [:],
                                controlScale: 0.8...1.4, colourBlindModes: ["off"])
        limits.sensitivityOptions = []
        limits.sensitivityRange = bad
        func run(_ s: Double) -> Double {
            var save = SaveGame.fresh(starterCar: "nippy")
            save.settings.steeringPreset.sensitivity = s
            return SaveRepair.repair(save, starterCar: "nippy", limits: limits).0.settings.steeringPreset.sensitivity
        }
        #expect(run(1000) == 2.0 && run(0.01) == 0.5)
    }
}
