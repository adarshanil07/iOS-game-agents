// Owner: platform-ui-engineer. Turns the saved graphics choice into a RenderQuality for the running session (T-104).
import CoreContracts
import GameWorld

/// Call `apply` at session start and whenever the setting, thermal state or Reduce Motion changes.
/// Rendering only; the simulation never sees it.
@MainActor
public enum QualityApplier {
    public static func quality(for settings: PlayerSettings, deviceTier: RenderQuality.Tier, thermalDowngrade: Bool,
                               systemReduceMotion: Bool) -> RenderQuality {
        RenderQuality.resolve(settings.graphicsQuality, deviceTier: deviceTier, thermalDowngrade: thermalDowngrade,
                              reduceMotion: settings.reduceMotion || systemReduceMotion)
    }

    @discardableResult
    public static func apply(_ settings: PlayerSettings, to session: any RunSessionDriving, deviceTier: RenderQuality.Tier,
                             thermalDowngrade: Bool = false, systemReduceMotion: Bool = false) -> RenderQuality {
        let q = quality(for: settings, deviceTier: deviceTier, thermalDowngrade: thermalDowngrade,
                        systemReduceMotion: systemReduceMotion)
        session.setQuality(q)
        return q
    }
}
