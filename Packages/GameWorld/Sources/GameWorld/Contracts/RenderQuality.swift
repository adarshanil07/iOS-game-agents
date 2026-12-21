// Owner: technical-architect (contract, T-122 C11). Do not edit; ask the architect.
import CoreContracts

/// What the renderer draws at (T-092 §3 "Quality tiers"). GameUI picks it from `PlayerSettings.graphicsQuality`
/// with `resolve(_:deviceTier:thermalDowngrade:reduceMotion:)` and hands it to the running session with
/// `RunSessionDriving.setQuality(_:)`. Tier-specific numbers (shadow distance, LOD distances, draw-call budgets)
/// are render tuning owned by GameWorld, not part of this contract. Rendering only: never read by GameCore,
/// so quality can change mid-run without affecting the simulation, replays or ghosts.
public struct RenderQuality: Hashable, Sendable {
    public enum Tier: String, Hashable, Sendable, CaseIterable, Comparable {
        /// A15 / iPhone 13 baseline.
        case low
        /// A17 Pro and later.
        case high

        public static func < (a: Tier, b: Tier) -> Bool { a == .low && b == .high }
        /// One tier down (thermal pressure); `low` stays `low`.
        /// Assumes exactly two tiers: it always returns `.low`. Adding a tier (for example `medium`) must rewrite
        /// this (and `<`) to step down one tier at a time.
        public var lowered: Tier { .low }
    }

    public var tier: Tier
    /// Per-feature overrides; nil = the tier's default (see the `…Enabled` properties).
    public var shadows: Bool?
    public var postProcessing: Bool?
    public var motionBlur: Bool?
    /// Reduce Motion in effect (in-game setting OR system setting): forces motion blur off whatever the overrides say.
    public var reduceMotion: Bool

    public init(tier: Tier, shadows: Bool? = nil, postProcessing: Bool? = nil, motionBlur: Bool? = nil,
                reduceMotion: Bool = false) {
        self.tier = tier; self.shadows = shadows; self.postProcessing = postProcessing; self.motionBlur = motionBlur
        self.reduceMotion = reduceMotion
    }

    /// Sun shadows: on in both tiers by default (Low limits casters and distance through render tuning).
    public var shadowsEnabled: Bool { shadows ?? true }
    /// Tone mapping, bloom and vignette post-process: High only by default.
    public var postProcessingEnabled: Bool { postProcessing ?? (tier == .high) }
    /// Motion blur: High only by default, never with Reduce Motion.
    public var motionBlurEnabled: Bool { !reduceMotion && (motionBlur ?? (tier == .high)) }

    /// The quality to render at.
    /// - Parameters:
    ///   - preference: the player's setting; `automatic` uses `deviceTier`, `low`/`high` pin the tier.
    ///   - deviceTier: the tier GameWorld detects for this device class.
    ///   - thermalDowngrade: true while the thermal monitor (GameWorld, with hysteresis so it does not flicker)
    ///     asks for one tier less; applies to pinned tiers too.
    ///   - reduceMotion: effective Reduce Motion.
    public static func resolve(_ preference: GraphicsQuality, deviceTier: Tier, thermalDowngrade: Bool,
                               reduceMotion: Bool) -> RenderQuality {
        let chosen: Tier
        switch preference {
        case .automatic: chosen = deviceTier
        case .low: chosen = .low
        case .high: chosen = .high
        }
        return RenderQuality(tier: thermalDowngrade ? chosen.lowered : chosen, reduceMotion: reduceMotion)
    }
}
