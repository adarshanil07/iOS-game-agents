// Owner: platform-ui-engineer (composition root). Starter from T-003.
import CoreContracts
import GameServices
import GameUI
import SwiftUI

@main
struct LondonDriveApp: App {
    private let services = AppServices.slice(flags: BuildFlags.current, leaderboards: BuildFlags.leaderboards())

    var body: some Scene {
        WindowGroup {
            RootView(services: services)
        }
    }
}

/// Build-time switches. Read once here and passed down; never remote, never a player setting.
enum BuildFlags {
    static var current: FeatureFlags {
        #if NINE_PLUS_BUILD
        .ninePlus
        #else
        .thirteenPlus
        #endif
    }

    /// Game Center code exists only in `App/Competitive/`, whose files are wrapped in
    /// `#if !NINE_PLUS_BUILD`, so the 9+ binary contains no Game Center code at all (D-A08).
    static func leaderboards() -> any LeaderboardService {
        #if NINE_PLUS_BUILD
        DisabledLeaderboards()
        #else
        CompetitiveServices.leaderboards()
        #endif
    }
}
