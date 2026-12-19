// Owner: technical-architect (contract). Do not edit; ask the architect.
//
// Apple frameworks live behind these protocols so GameUI and tests can use fakes. Implementations are
// actors or @MainActor classes owned by platform-ui-engineer. Everything crossing actors is Sendable.
import CoreContracts
import Foundation

// MARK: Saves

/// Result of loading the save. Tampered or out-of-range values are reset individually (not the whole save)
/// and listed in `repairedFields`, without punishing the player (docs/SECURITY.md §6).
public struct SaveLoadResult: Sendable, Hashable {
    public var save: SaveGame
    public var repairedFields: [String]
    public var wasFresh: Bool
    public init(save: SaveGame, repairedFields: [String], wasFresh: Bool) {
        self.save = save; self.repairedFields = repairedFields; self.wasFresh = wasFresh
    }
}

/// Local save file: Application Support/Saves/save.json, envelope { formatVersion, payload, mac } where
/// mac = HMAC-SHA256(payload) with a per-install random key in the Keychain. Atomic write + one backup.
public protocol SaveStore: Sendable {
    func load(starterCar: CarID) async -> SaveLoadResult
    func save(_ save: SaveGame) async throws
}

// MARK: Ads (docs/SECURITY.md R-01; no ad SDK in the slice)

public enum AdPlacement: String, Sendable, Hashable, CaseIterable {
    case rewardedDoublePayout, rewardedContinue, rewardedGarageCoins, rewardedCalendarDouble, interstitialAfterRun, banner
}

public enum AdOutcome: Sendable, Hashable {
    /// Rewarded ad watched to the end: grant the fixed, pre-announced reward.
    case rewarded
    case dismissed
    case unavailable
}

/// Every ad goes through this. Requests are always non-personalised with child treatment, no IDFA and no
/// tracking (user decision: no ATT). The default implementation is `NoAdsProvider`; an approved network
/// lives in its own package so removing it is deleting that package and one line in the App target.
@MainActor
public protocol AdProvider: AnyObject {
    func isReady(_ placement: AdPlacement) -> Bool
    func show(_ placement: AdPlacement) async -> AdOutcome
    /// Called when "Remove Ads" is owned; non-rewarded placements stop for good.
    func setAdsRemoved(_ removed: Bool)
}

// MARK: Game Center (only when FeatureFlags.competitiveFeaturesEnabled)

/// Leaderboard ids follow docs/GROWTH.md 1.2 (`lb.tt.<section>`, `lb.st.<route>`, `lb.cl.<section>`,
/// `lb.weekly.featured`); never the working title.
public protocol LeaderboardService: Sendable {
    /// False in the 9+ build: no Game Center call is ever made.
    var isEnabled: Bool { get }
    /// Submits a ranked result after GameCore's plausibility check passed.
    func submit(_ result: RunResult, boardID: String) async
}

// MARK: Purchases (StoreKit 2)

/// Product ids are `com.adarshanil.londondrive.<name>` (docs/MONETIZATION.md uses `<bundle>.<name>`).
/// Grants happen only for `.verified` transactions; refunds revoke per docs/SECURITY.md §6.
public protocol PurchaseService: Sendable {
    func products() async -> [StoreProduct]
    func purchase(_ productID: String) async -> PurchaseOutcome
    /// Long-lived `Transaction.updates` listener; the owner cancels the returned task.
    func startListening(onGrant: @escaping @Sendable (Grant) async -> Void) -> Task<Void, Never>
}

public struct StoreProduct: Sendable, Hashable {
    public var id: String
    public var displayPrice: String
    public init(id: String, displayPrice: String) { self.id = id; self.displayPrice = displayPrice }
}

public enum PurchaseOutcome: Sendable, Hashable { case purchased(Grant), cancelled, pending, failed }

public struct Grant: Sendable, Hashable {
    public var productID: String
    public var revoked: Bool
    public init(productID: String, revoked: Bool) { self.productID = productID; self.revoked = revoked }
}

// MARK: Age assurance (docs/SECURITY.md §4, R-05)

public enum AgeBand: String, Sendable, Hashable { case unknown, declined, under13, from13to15, from16to17, adult }

public struct AgeSignals: Sendable, Hashable {
    /// From the Declared Age Range API where available (iOS 26.2+ signals); `.unknown` otherwise.
    public var band: AgeBand
    /// True where a law requires extra steps (e.g. Texas); from the same API.
    public var regulatedRegion: Bool
    /// StoreKit `ageRatingCode` of the installed app, if available.
    public var ageRatingCode: Int?
    public init(band: AgeBand, regulatedRegion: Bool, ageRatingCode: Int?) {
        self.band = band; self.regulatedRegion = regulatedRegion; self.ageRatingCode = ageRatingCode
    }
    public static let unknown = AgeSignals(band: .unknown, regulatedRegion: false, ageRatingCode: nil)
}

public enum ConsentOutcome: Sendable, Hashable { case approved, declined, pending, notRequired }

/// Read-only age signals plus PermissionKit's significant-change consent. Child treatment (no tracking,
/// non-personalised ads, no nudges) is on for everyone regardless of the band: signals never relax it.
/// Re-checked at every launch and on returning to the foreground (no server, see ARCHITECTURE R-05).
public protocol AgeAssuranceService: Sendable {
    func currentSignals() async -> AgeSignals
    /// Asks for parental consent for a registered significant change (docs/SECURITY.md §5) where required.
    func requestSignificantChangeConsent(changeID: String) async -> ConsentOutcome
}

// MARK: Feel (haptics + audio, `feel.json`)

/// Turns simulation events into haptics and sounds (GDD §8 rows). Respects the haptics toggle and
/// Reduce Motion. Never changes game state.
@MainActor
public protocol FeelPlaying: AnyObject {
    func react(to events: [GameEvent], hud: HUDSnapshot)
    func setHapticsEnabled(_ enabled: Bool)
    /// The in-game Reduce Motion setting; the effective value is this OR the system setting.
    func setReduceMotion(_ enabled: Bool)
    /// Sound-effects volume, 0...1 (Settings slider); music is separate.
    func setEffectsVolume(_ volume: Double)
    /// Builds sounds before the first countdown so it does not hitch. Call once while loading.
    func warmUp()
    /// Silences everything, including the engine and wind loops. Call on pause, on leaving a run and when the
    /// app stops being active; the next `react` during a run starts the loops again.
    func stopAll()
}

// MARK: Time (GameCore never reads the clock; services do and pass values in)

public protocol WallClock: Sendable {
    func now() -> Date
}
