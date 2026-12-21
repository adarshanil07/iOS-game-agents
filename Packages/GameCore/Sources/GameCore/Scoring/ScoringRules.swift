// Owner: gameplay-engineer (T-026). `data/tuning/scoring.json`: every number the points rules read (GDD 4.4, 4.5).
import CoreContracts

public struct ScoringRules: TuningFile {
    public static let fileName = "scoring.json"

    public struct NearMissRules: Decodable, Sendable {
        public var maxGapMetres: Double
        public var minGapMetres: Double
        public var minPlayerSpeedMps: Double
        public var basePoints: Double
        public var closenessFactorAtMaxGap: Double
        public var closenessFactorAtMinGap: Double
        public var speedFactorReferenceMps: Double
        public var speedFactorMax: Double
        public var policeCarMultiplier: Double
        public var busOrLorryMultiplier: Double
    }
    public struct ChainRules: Decodable, Sendable {
        public var windowSeconds: Double
        public var multiplierStep: Double
        public var multiplierMax: Double
    }
    public struct SpeedBonusRules: Decodable, Sendable {
        public var thresholdMps: Double
        public var pointsPerSecond: Double
        public var modes: [String]
    }
    public struct CleanStretchRules: Decodable, Sendable {
        public var lengthMetres: Double
        public var points: Int
    }
    public struct CleanLicenceRules: Decodable, Sendable {
        public var cameraPassedLegallyPoints: Int
        public var distancePointsPerMetre: Double
    }

    public var distancePointsPerMetre: Double
    public var nearMiss: NearMissRules
    public var chain: ChainRules
    public var speedBonus: SpeedBonusRules
    public var cleanStretch: CleanStretchRules
    public var sectionFinishPoints: Int
    public var cleanLicence: CleanLicenceRules
    /// T-103: not yet in `scoring.json` (proposed in docs/reports/T-103-gameplay-engineer.md); nil = `.standard`.
    public var driftM2: DriftRules?
    public var surfacePenaltiesM2: SurfacePenaltyRules?

    var drift: DriftRules { driftM2 ?? .standard }
    var surfacePenalties: SurfacePenaltyRules { surfacePenaltiesM2 ?? .standard }
}
