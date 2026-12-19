// Owner: platform-ui-engineer. Starter from T-003.
import CoreContracts
import Foundation
import GameServices
import GameWorld

/// Everything the UI needs, built once in the App target's composition root and passed down.
@MainActor
public struct AppServices {
    public let flags: FeatureFlags
    public let saves: any SaveStore
    public let ads: any AdProvider
    public let leaderboards: any LeaderboardService
    public let age: any AgeAssuranceService
    /// Haptics and audio; nil until the feel task is wired (T-031). The settings toggle talks to it.
    public let feel: (any FeelPlaying)?
    /// Starts a run. The slice shell uses a scripted `PreviewRunSession` until the real `RunSession` lands (T-027/T-031).
    public let makeSession: @MainActor () -> any RunSessionDriving
    /// Where `data/tuning` is read from; the app bundle's `tuning/` folder by default.
    public let loadTuning: @MainActor () throws -> UITuning

    public init(flags: FeatureFlags, saves: any SaveStore, ads: any AdProvider,
                leaderboards: any LeaderboardService, age: any AgeAssuranceService, feel: (any FeelPlaying)? = nil,
                // TODO(T-031): replace PreviewRunSession with the real RunSession as the default makeSession.
                makeSession: @escaping @MainActor () -> any RunSessionDriving = { PreviewRunSession.fromLaunchArguments() },
                loadTuning: @escaping @MainActor () throws -> UITuning = { try UITuning.loadFromBundle() }) {
        self.flags = flags; self.saves = saves; self.ads = ads; self.leaderboards = leaderboards; self.age = age
        self.feel = feel; self.makeSession = makeSession; self.loadTuning = loadTuning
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
