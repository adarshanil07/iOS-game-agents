// Owner: qa-engineer (starter test written by technical-architect in T-003).
import CoreContracts
import GameServices
import Testing
@testable import GameUI

@Suite struct AppServicesTests {
    @Test @MainActor func rankedToggleFollowsCompetitiveSwitch() {
        #expect(AppServices.slice(flags: .thirteenPlus).showsRankedToggle)
        #expect(!AppServices.slice(flags: .ninePlus).showsRankedToggle)
        #expect(!AppServices.slice(flags: .ninePlus).leaderboards.isEnabled)
    }

    /// Stand-in for a Game Center service, to prove the 9+ wiring refuses it.
    struct EnabledLeaderboards: LeaderboardService {
        var isEnabled: Bool { true }
        func submit(_ result: RunResult, boardID: String) async {}
    }

    @Test @MainActor func ninePlusNeverGetsAnEnabledLeaderboard() {
        #expect(AppServices.slice(flags: .thirteenPlus, leaderboards: EnabledLeaderboards()).leaderboards.isEnabled)
        #expect(!AppServices.slice(flags: .ninePlus, leaderboards: EnabledLeaderboards()).leaderboards.isEnabled)
    }
}
