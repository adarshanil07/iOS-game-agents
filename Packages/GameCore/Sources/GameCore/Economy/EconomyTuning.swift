// Owner: gameplay-engineer (T-026). `economy.json` and `progression.json`: what a run pays (GDD 5, 7).
import CoreContracts

public struct EconomyTuning: TuningFile {
    public static let fileName = "economy.json"
    public struct RunPayout: Decodable, Sendable {
        public var coinsPerPoint: Double
        public var finishCoinBonus: Int
    }
    public struct MedalCoins: Decodable, Sendable {
        public var bronze: Int
        public var silver: Int
        public var gold: Int
    }
    public struct SaveLimits: Decodable, Sendable { public var maxCoins: Int }
    public var runPayout: RunPayout
    public var medalFirstTimeCoins: MedalCoins
    public var saveLimits: SaveLimits
}

public struct ProgressionTuning: TuningFile {
    public static let fileName = "progression.json"
    public struct XP: Decodable, Sendable {
        public var xpPerPoint: Double
        public var xpForFinishingSection: Int
    }
    public struct SaveLimits: Decodable, Sendable { public var maxXP: Int }
    public var xp: XP
    public var saveLimits: SaveLimits
}
