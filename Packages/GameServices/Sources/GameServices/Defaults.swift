// Owner: platform-ui-engineer. Starter implementations from T-003.
import CoreContracts
import Foundation

/// The slice ships with no ads: every placement is unavailable.
@MainActor
public final class NoAdsProvider: AdProvider {
    public init() {}
    public func isReady(_ placement: AdPlacement) -> Bool { false }
    public func show(_ placement: AdPlacement) async -> AdOutcome { .unavailable }
    public func setAdsRemoved(_ removed: Bool) {}
}

/// Used whenever competitive features are off (9+ build) and in the slice: makes no Game Center calls.
public struct DisabledLeaderboards: LeaderboardService {
    public init() {}
    public var isEnabled: Bool { false }
    public func submit(_ result: RunResult, boardID: String) async {}
}

/// In-memory save store for tests and previews.
public actor InMemorySaveStore: SaveStore {
    private var stored: SaveGame?
    public init(initial: SaveGame? = nil) { stored = initial }
    public func load(starterCar: CarID) async -> SaveLoadResult {
        if let stored { return SaveLoadResult(save: stored, repairedFields: [], wasFresh: false) }
        return SaveLoadResult(save: .fresh(starterCar: starterCar), repairedFields: [], wasFresh: true)
    }
    public func save(_ save: SaveGame) async throws { stored = save }
}

public struct SystemWallClock: WallClock {
    public init() {}
    public func now() -> Date { Date() }
}

/// No age signals (simulator, older OS). Child treatment stays on regardless.
public struct UnknownAgeAssurance: AgeAssuranceService {
    public init() {}
    public func currentSignals() async -> AgeSignals { .unknown }
    public func requestSignificantChangeConsent(changeID: String) async -> ConsentOutcome { .notRequired }
}
