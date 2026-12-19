// Owner: gameplay-engineer (T-025). GDD 4.6.
import CoreContracts

/// `data/tuning/enforcement.json` (the parts speed cameras and vans read). Unknown keys are ignored until
/// a task needs them (average speed, red light, bus lane, box junction, roadworks, signals).
public struct EnforcementTuning: TuningFile {
    public static let fileName = "enforcement.json"

    public struct SpeedTolerance: Decodable, Sendable {
        public var percentOfLimit: Double
        public var plusMph: Double
    }
    public struct Warning: Decodable, Sendable {
        public var hudWarningDistanceMetres: Double
        public var beepAtDistancesMetres: [Double]
    }
    public struct FixedSpeed: Decodable, Sendable {
        public var flashSeconds: Double
        public var maxTicketsPerPass: Int
    }
    public struct MobileVan: Decodable, Sendable {
        public var modes: [String]
        public var vansPerSection: Int
        public var timeTrialSections: [String]
        public var timeTrialVansPerSection: Int
        public var placementSeedSalt: UInt64
        public var detectionRangeMetres: Double
        public var minSpacingMetres: Double
        public var requiresLineOfSight: Bool
        public var lineOfSightFromHeightMetres: Double
        public var lineOfSightToHeightMetres: Double
        public var lineOfSightBlockedByVehiclesTallerThanMetres: Double
        public var maxTicketsPerPass: Int
    }
    public struct TicketEffect: Decodable, Sendable {
        public var timePenaltySeconds: Double
        public var coinFine: Int
        public var endsRun: Bool
        public var breaksChain: Bool
    }

    public var speedTolerance: SpeedTolerance
    public var warning: Warning
    public var fixedSpeed: FixedSpeed
    public var mobileVan: MobileVan
    /// Keyed by `GameMode` raw value.
    public var ticketEffectByMode: [String: TicketEffect]

    /// Fails closed on values that would make cameras silently do nothing.
    func validate() throws {
        func fail(_ reason: String) -> DataError { .invalid(file: Self.fileName, reason: reason) }
        guard speedTolerance.percentOfLimit >= 0, speedTolerance.plusMph >= 0 else { throw fail("negative speedTolerance") }
        guard warning.hudWarningDistanceMetres > 0 else { throw fail("hudWarningDistanceMetres must be positive") }
        guard fixedSpeed.maxTicketsPerPass >= 1, mobileVan.maxTicketsPerPass >= 1 else { throw fail("maxTicketsPerPass < 1") }
        guard mobileVan.detectionRangeMetres > 0 else { throw fail("detectionRangeMetres must be positive") }
        for mode in GameMode.allCases where ticketEffectByMode[mode.rawValue] == nil {
            throw fail("ticketEffectByMode has no entry for \(mode.rawValue)")
        }
    }

    /// Speed (mph) above which a camera with `limitMph` issues an offence: limit x (1 + percent/100) + plusMph.
    public func offenceThresholdMph(limitMph: Int) -> Double {
        Double(limitMph) * (1 + speedTolerance.percentOfLimit / 100) + speedTolerance.plusMph
    }
}
