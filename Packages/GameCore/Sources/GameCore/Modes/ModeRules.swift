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
    public var medals: MedalRules
    public var saveLimits: SaveLimits
}
