// Owner: qa-engineer (starter tests written by technical-architect in T-003).
import CoreContracts
import Testing
@testable import GameServices

@Suite struct DefaultsTests {
    @Test @MainActor func noAdsIsNeverReady() async {
        let ads = NoAdsProvider()
        for placement in AdPlacement.allCases { #expect(!ads.isReady(placement)) }
        #expect(await ads.show(.rewardedDoublePayout) == .unavailable)
    }

    @Test func disabledLeaderboardsAreOff() {
        #expect(!DisabledLeaderboards().isEnabled)
    }

    @Test func freshSaveThenRoundTrip() async throws {
        let store = InMemorySaveStore()
        let first = await store.load(starterCar: "nippy")
        #expect(first.wasFresh)
        #expect(first.save.coins == 0)
        var save = first.save
        save.coins = 120
        try await store.save(save)
        #expect(await store.load(starterCar: "nippy").save.coins == 120)
    }
}
