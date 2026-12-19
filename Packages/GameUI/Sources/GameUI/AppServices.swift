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

    /// Slice wiring: no ads, no Game Center, in-memory saves until the save task lands.
    public static func slice(flags: FeatureFlags) -> AppServices {
        AppServices(flags: flags, saves: InMemorySaveStore(), ads: NoAdsProvider(),
                    leaderboards: DisabledLeaderboards(), age: UnknownAgeAssurance())
    }

    /// The ranked toggle is shown only in the 13+ build (GDD 5.1).
    public var showsRankedToggle: Bool { flags.competitiveFeaturesEnabled }
}
