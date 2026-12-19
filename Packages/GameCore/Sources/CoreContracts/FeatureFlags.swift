// Owner: technical-architect (contract). Do not edit; ask the architect.

/// Build-time feature switches (GDD 5.1, docs/SECURITY.md 4a). Created once in the App target's
/// composition root from a compile-time condition set in `Config/*.xcconfig`, then passed down.
/// Never remote, never stored, never a player setting.
public struct FeatureFlags: Hashable, Codable, Sendable {
    /// `competitiveFeaturesEnabled` (modes.json: competitiveSwitch). true = 13+ build: ranked toggle,
    /// Game Center leaderboards and challenges, compete events, share buttons, Drive Together.
    /// false = 9+ build: all of those are absent (not just hidden) and every run is unranked.
    public let competitiveFeaturesEnabled: Bool

    public init(competitiveFeaturesEnabled: Bool) {
        self.competitiveFeaturesEnabled = competitiveFeaturesEnabled
    }

    /// The 13+ build (ships first).
    public static let thirteenPlus = FeatureFlags(competitiveFeaturesEnabled: true)
    /// The 9+ build.
    public static let ninePlus = FeatureFlags(competitiveFeaturesEnabled: false)

    /// A run may be ranked only when the switch is on and the player asked for it.
    public func allowsRanked(requested: Bool) -> Bool { competitiveFeaturesEnabled && requested }
}
