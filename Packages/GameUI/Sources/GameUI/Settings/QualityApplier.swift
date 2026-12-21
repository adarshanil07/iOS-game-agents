// Owner: platform-ui-engineer. Turns the saved graphics choice into a RenderQuality for the running session (T-104).
import CoreContracts
import Foundation
import GameWorld

/// `RunViewModel.refreshQuality` calls `quality(for:...)` at run start and whenever the setting, thermal state or Reduce Motion changes.
/// Rendering only; the simulation never sees it.
@MainActor
public enum QualityApplier {
    public static func quality(for settings: PlayerSettings, deviceTier: RenderQuality.Tier, thermalDowngrade: Bool,
                               systemReduceMotion: Bool) -> RenderQuality {
        RenderQuality.resolve(settings.graphicsQuality, deviceTier: deviceTier, thermalDowngrade: thermalDowngrade,
                              reduceMotion: settings.reduceMotion || systemReduceMotion)
    }

    /// Which tier this device renders at under Automatic. GameWorld offers no detection, so this uses installed memory:
    /// the A15 baseline phones have 4-6 GB, the A17 Pro class has 8 GB or more.
    public static func detectDeviceTier(physicalMemoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory) -> RenderQuality.Tier {
        physicalMemoryBytes >= 7 * 1024 * 1024 * 1024 ? .high : .low
    }
}
