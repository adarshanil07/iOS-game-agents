// Owner: platform-ui-engineer. Starter from T-003.
import CoreContracts
import GameServices

/// Everything the UI needs, built once in the App target's composition root and passed down.
@MainActor
public struct AppServices {
    public let flags: FeatureFlags
    public let saves: any SaveStore
    public let ads: any AdProvider
    public let leaderboards: any LeaderboardService
    public let age: any AgeAssuranceService

    public init(flags: FeatureFlags, saves: any SaveStore, ads: any AdProvider,
                leaderboards: any LeaderboardService, age: any AgeAssuranceService) {
        self.flags = flags; self.saves = saves; self.ads = ads; self.leaderboards = leaderboards; self.age = age
    }

    /// Slice wiring: no ads, in-memory saves until the save task lands. `leaderboards` comes from the App
    /// target's compile-gated `App/Competitive/` code (D-A08); it is ignored and replaced by
    /// `DisabledLeaderboards` whenever competitive features are off, as a second guard.
    public static func slice(flags: FeatureFlags,
                             leaderboards: any LeaderboardService = DisabledLeaderboards()) -> AppServices {
        AppServices(flags: flags, saves: InMemorySaveStore(), ads: NoAdsProvider(),
                    leaderboards: flags.competitiveFeaturesEnabled ? leaderboards : DisabledLeaderboards(),
                    age: UnknownAgeAssurance())
    }

    /// The ranked toggle is shown only in the 13+ build (GDD 5.1).
    public var showsRankedToggle: Bool { flags.competitiveFeaturesEnabled }
}
