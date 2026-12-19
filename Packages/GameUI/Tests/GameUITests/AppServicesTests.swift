// Owner: qa-engineer (starter test written by technical-architect in T-003).
import CoreContracts
import Testing
@testable import GameUI

@Suite struct AppServicesTests {
    @Test @MainActor func rankedToggleFollowsCompetitiveSwitch() {
        #expect(AppServices.slice(flags: .thirteenPlus).showsRankedToggle)
        #expect(!AppServices.slice(flags: .ninePlus).showsRankedToggle)
        #expect(!AppServices.slice(flags: .ninePlus).leaderboards.isEnabled)
    }
}
