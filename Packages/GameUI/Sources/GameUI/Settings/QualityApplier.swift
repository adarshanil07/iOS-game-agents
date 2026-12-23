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

    /// Which tier this device renders at under Automatic (`graphics.json: deviceTier`, T-129): a listed model is high,
    /// else enough memory is high, else the default tier. The simulator reports "arm64", so the memory rule applies there.
    public static func detectDeviceTier(physicalMemoryBytes: UInt64 = ProcessInfo.processInfo.physicalMemory,
                                        model: String = DeviceTierRule.machineIdentifier(),
                                        rule: DeviceTierRule = .loadFromBundle()) -> RenderQuality.Tier {
        rule.tier(model: model, physicalMemoryBytes: physicalMemoryBytes)
    }
}

/// `graphics.json: deviceTier`. If the file is missing or unreadable the shipped behaviour applies (7 GiB, default low).
public struct DeviceTierRule: TuningFile, Hashable {
    public static let fileName = "graphics.json"
    public struct Body: Decodable, Sendable, Hashable {
        public var highTierModels: [String]
        public var minPhysicalMemoryGBForHigh: Double
        public var defaultTier: String
        public var tiers: [String]
    }
    public var deviceTier: Body
    public init(highTierModels: [String], minPhysicalMemoryGBForHigh: Double, defaultTier: String = "low") {
        deviceTier = Body(highTierModels: highTierModels, minPhysicalMemoryGBForHigh: minPhysicalMemoryGBForHigh,
                          defaultTier: defaultTier, tiers: ["low", "high"])
    }

    public static let fallback = DeviceTierRule(highTierModels: [], minPhysicalMemoryGBForHigh: 7)

    public func tier(model: String, physicalMemoryBytes: UInt64) -> RenderQuality.Tier {
        let d = deviceTier
        if d.highTierModels.contains(model) { return .high }
        if d.minPhysicalMemoryGBForHigh.isFinite, Double(physicalMemoryBytes) >= d.minPhysicalMemoryGBForHigh * 1_073_741_824 { return .high }
        return d.defaultTier == "high" && d.tiers.contains("high") ? .high : .low
    }

    public static func loadFromBundle(_ bundle: Bundle = .main) -> DeviceTierRule {
        guard let base = bundle.resourceURL,
              let rule = try? TuningLoader(source: .directory(base.appending(path: "tuning"))).load(DeviceTierRule.self)
        else { return .fallback }
        return rule
    }

    /// `utsname.machine`, for example "iPhone17,1".
    public static func machineIdentifier() -> String {
        var info = utsname()
        uname(&info)
        return withUnsafeBytes(of: &info.machine) { raw in
            String(decoding: raw.prefix { $0 != 0 }, as: UTF8.self)
        }
    }
}
