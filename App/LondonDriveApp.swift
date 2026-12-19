// Owner: platform-ui-engineer (composition root). Starter from T-003.
import CoreContracts
import GameUI
import SwiftUI

@main
struct LondonDriveApp: App {
    private let services = AppServices.slice(flags: BuildFlags.current)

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
}
