// Owner: gameplay-engineer (T-026). `data/tuning/modes.json`: medals and the Time Trial cap (GDD 4.8, 5).
import CoreContracts

public struct ModeRules: TuningFile {
    public static let fileName = "modes.json"

    public struct TimeTrialMedals: Decodable, Hashable, Sendable {
        public var gold: Double
        public var silver: Double
        public var bronze: Double
        public var timeCap: Double
    }
    public struct ShakeTheTailScore: Decodable, Sendable {
        public var bronze: Int
        public var silver: Int
        public var gold: Int
    }
    public struct CleanLicenceMedals: Decodable, Sendable {
        public var silverMaxTimeFactorOfLimitTime: Double
        public var goldMaxTimeFactorOfLimitTime: Double
    }
    public struct MedalRules: Decodable, Sendable {
        public var timeTrial: [String: TimeTrialMedals]
        public var shakeTheTailScore: ShakeTheTailScore
        public var cleanLicence: CleanLicenceMedals
    }
    /// `modes.json: saveLimits`: the fastest a section can physically be driven (seconds), per section or route id.
    public struct SaveLimits: Decodable, Sendable {
        public var minPhysicalSeconds: [String: Double]
    }
    /// `modes.json: seeds`. Only the Time Trial traffic seeds are read here (T-046); the other keys are prose.
    public struct Seeds: Decodable, Sendable {
        /// Section id to traffic seed. JSON that is not an integer fails the decode.
        public var trafficSeedBySection: [String: Int]?
    }
    public var medals: MedalRules
    public var seeds: Seeds?
    public var saveLimits: SaveLimits

    /// The fixed Time Trial traffic seed of a section (same for every player), or nil if none is set.
    /// The tuning load guarantees one for every `medals.timeTrial` section.
    public func trafficSeed(forSection section: String) -> UInt64? {
        guard let seed = seeds?.trafficSeedBySection?[section], seed >= 0 else { return nil }
        return UInt64(seed)
    }
}
