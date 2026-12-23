// Owner: platform-ui-engineer. Everything the shell reads from data/tuning at launch, and what it derives from it.
import CoreContracts
import Foundation
import GameCore
import GameServices

/// `cars.json` as GameUI needs it: which car the slice uses (`sliceCar: true`).
struct SliceCarTuning: TuningFile {
    static let fileName = "cars.json"
    struct Car: Decodable, Sendable { var id: CarID; var sliceCar: Bool? }
    var cars: [Car]
}

/// UI, game-rule and feel tuning, loaded together so a bad file fails the launch with one clear message.
public struct GameConfig: Sendable {
    public var ui: UITuning
    public var core: CoreTuning
    public var feel: FeelTuning
    /// The slice car: the one `cars.json` marks `sliceCar`.
    public var sliceCar: CarID
    /// Steering schemes and sensitivities Settings offers and the save is checked against (`controls.json`).
    public var steering: SteeringOptions
    public init(ui: UITuning, core: CoreTuning, feel: FeelTuning, sliceCar: CarID, steering: SteeringOptions = .fallback) {
        self.ui = ui; self.core = core; self.feel = feel; self.sliceCar = sliceCar; self.steering = steering
    }

    public static func load(_ loader: TuningLoader) throws -> GameConfig {
        guard let car = try loader.load(SliceCarTuning.self).cars.first(where: { $0.sliceCar == true }) else {
            throw DataError.invalid(file: SliceCarTuning.fileName, reason: "no car is marked sliceCar")
        }
        return GameConfig(ui: try UITuning.load(loader), core: try CoreTuning.load(loader),
                          feel: try loader.load(FeelTuning.self), sliceCar: car.id,
                          steering: try loader.load(SteeringOptions.self))
    }

    public static func loadFromBundle(_ bundle: Bundle = .main) throws -> GameConfig {
        guard let base = bundle.resourceURL else { throw DataError.missingFile("tuning folder") }
        return try load(TuningLoader(source: .directory(base.appending(path: "tuning"))))
    }

    /// The Time Trial section of the slice, and its car, both from tuning.
    public static let sliceSection: SectionID = "r1s1"

    /// Range checks for loading a save, built entirely from tuning (never from literals).
    public func saveLimits() throws -> SaveLimits {
        let options = ui.controls.pedals.sizeScaleOptions
        guard let lo = options.min(), let hi = options.max() else {
            throw DataError.invalid(file: ControlsTuning.fileName, reason: "pedals.sizeScaleOptions is empty")
        }
        var minimums: [SectionID: Double] = [:]
        for (section, seconds) in core.modeRules.saveLimits.minPhysicalSeconds { minimums[SectionID(section)] = seconds }
        return SaveLimits(maxCoins: core.economy.saveLimits.maxCoins, maxXP: core.progression.saveLimits.maxXP,
                          knownCars: Set(core.cars.cars.map(\.id)), minimumSecondsBySection: minimums,
                          controlScale: lo...hi, colourBlindModes: Set(ui.hud.colourBlindModes),
                          steeringSchemes: Set(steering.schemes), sensitivityOptions: steering.sensitivities,
                          sensitivityRange: ui.controls.steeringM2?.sensitivityRange ?? .fallback)
    }

    /// A Time Trial attempt on the slice section: the section's fixed traffic seed, a van seed drawn per attempt.
    public func timeTrialSetup(vanSeed: UInt64) throws -> RunSetup {
        guard let seed = core.modeRules.trafficSeed(forSection: Self.sliceSection.rawValue) else {
            throw DataError.invalid(file: ModeRules.fileName, reason: "no traffic seed for \(Self.sliceSection.rawValue)")
        }
        return RunSetup(mode: .timeTrial, sections: [Self.sliceSection], car: sliceCar, ranked: false, seed: seed,
                        gameClock: try Self.gameClock(weekday: core.world.gameClock.weekday, time: core.world.gameClock.time), vanSeed: vanSeed)
    }

    /// `world.json: gameClock` ("Tuesday", "14:00") to a `GameClock` (1 = Monday). Unknown values throw.
    static func gameClock(weekday: String, time: String) throws -> GameClock {
        let days = ["monday", "tuesday", "wednesday", "thursday", "friday", "saturday", "sunday"]
        guard let index = days.firstIndex(of: weekday.lowercased()) else {
            throw DataError.invalid(file: WorldTuning.fileName, reason: "unknown weekday \(weekday)")
        }
        let parts = time.split(separator: ":").compactMap { Int($0) }
        guard parts.count == 2, (0..<24).contains(parts[0]), (0..<60).contains(parts[1]) else {
            throw DataError.invalid(file: WorldTuning.fileName, reason: "bad time \(time)")
        }
        return GameClock(weekday: index + 1, secondsSinceMidnight: Double(parts[0] * 3600 + parts[1] * 60))
    }
}
