// Owner: technical-architect (contract). Do not edit; ask the architect.
import Foundation

/// The player's saved progress (single local file). Coins and XP change only through GameCore rules
/// (`Economy` in GameCore applies a `RunResult`); GameServices only stores and verifies this value.
/// Collections are arrays sorted by key so encoding is stable (checksums, diffs, tests).
///
/// Versions: 1 = slice; 2 = M2 settings (`PlayerSettings.graphicsQuality`, `steeringPreset`, `assists`; T-122 C10).
/// Every older version has a step in `migrationSteps`.
public struct SaveGame: Hashable, Codable, Sendable {
    public static let currentVersion = 2

    /// One `vN -> vN+1` step over the payload JSON bytes. GameServices' `SaveMigrator.standard` chains these.
    public typealias MigrationStep = @Sendable (Data) throws -> Data

    /// Steps keyed by the version they upgrade from. Each step must leave `version` = from + 1.
    public static let migrationSteps: [Int: MigrationStep] = [1: migrateV1ToV2]

    /// v1 -> v2: only `version` changes. The new `PlayerSettings` keys are absent in v1 and decode to their
    /// defaults (`PlayerSettings.defaults`), so nothing else is written. Every other key and value is kept.
    public static func migrateV1ToV2(_ payload: Data) throws -> Data {
        guard var json = try JSONSerialization.jsonObject(with: payload) as? [String: Any] else {
            throw MigrationError.notAnObject
        }
        guard (json["version"] as? Int) == 1 else { throw MigrationError.unexpectedVersion }
        json["version"] = 2
        return try JSONSerialization.data(withJSONObject: json, options: [.sortedKeys])
    }

    public enum MigrationError: Error, Hashable, Sendable { case notAnObject, unexpectedVersion }

    public var version: Int
    public var coins: Int
    public var xp: Int
    public var ownedCars: [CarID]
    public var selectedCar: CarID
    public var bests: [SectionBest]
    public var settings: PlayerSettings
    public var tutorialCompleted: Bool

    public init(version: Int = SaveGame.currentVersion, coins: Int, xp: Int, ownedCars: [CarID], selectedCar: CarID,
                bests: [SectionBest], settings: PlayerSettings, tutorialCompleted: Bool) {
        self.version = version; self.coins = coins; self.xp = xp; self.ownedCars = ownedCars
        self.selectedCar = selectedCar; self.bests = bests; self.settings = settings
        self.tutorialCompleted = tutorialCompleted
    }

    /// A fresh save: 0 Coins, the starter car. Starter car id comes from `cars.json` (`sliceCar`).
    public static func fresh(starterCar: CarID) -> SaveGame {
        SaveGame(coins: 0, xp: 0, ownedCars: [starterCar], selectedCar: starterCar, bests: [],
                 settings: .defaults, tutorialCompleted: false)
    }
}

/// Personal best for one section, mode and ranked setting.
public struct SectionBest: Hashable, Codable, Sendable {
    public var section: SectionID
    public var mode: GameMode
    public var ranked: Bool
    /// Time Trial final time; nil for points modes.
    public var bestFinalSeconds: Double?
    /// Best points for points modes; nil for Time Trial. Display only: never submit or back-fill it to a
    /// leaderboard, and never grant Coins, XP, medals or achievements from it. Leaderboard scores come only from
    /// the `RunResult` of a run that just finished in this session and passed `RunPlausibility` (docs/SECURITY.md).
    public var bestPoints: Int?
    public var bestMedal: Medal?
    /// File name of the stored ghost (`<id>.ghost`), v1.
    public var ghostFile: String?
    public init(section: SectionID, mode: GameMode, ranked: Bool, bestFinalSeconds: Double?, bestPoints: Int?,
                bestMedal: Medal?, ghostFile: String?) {
        self.section = section; self.mode = mode; self.ranked = ranked; self.bestFinalSeconds = bestFinalSeconds
        self.bestPoints = bestPoints; self.bestMedal = bestMedal; self.ghostFile = ghostFile
    }
}

/// Player settings. v1 (slice): Reduce Motion, haptics, colour-blind HUD, control size, volumes. v2 (T-122 C10):
/// graphics quality, steering preset, driving assists. The v2 keys are omitted from the JSON while they hold
/// their default and decode to it when absent, so a v1 file decodes and re-encodes byte for byte (D-A28).
/// GameServices' `SaveRepair` must reset out-of-range values (unknown `steeringPreset.scheme`, sensitivity not
/// in `controls.json: steeringM2.sensitivityOptions`) to these defaults.
public struct PlayerSettings: Hashable, Codable, Sendable {
    /// In-game Reduce Motion. Effective Reduce Motion = this OR the system setting.
    public var reduceMotion: Bool
    public var hapticsEnabled: Bool
    /// One of `hud.json: colourBlindModes` ("off", "protanopia", ...).
    public var colourBlindMode: String
    /// Control size multiplier (v1, `controls.json`).
    public var controlScale: Double
    public var musicVolume: Double
    public var effectsVolume: Double
    /// Renderer tier the player picked (v2). GameWorld resolves it to a `RenderQuality` with the device class and
    /// thermal state.
    public var graphicsQuality: GraphicsQuality
    /// Steering scheme and sensitivity (v2).
    public var steeringPreset: SteeringPreset
    /// Assists new unranked runs use (v2): copied into `RunSetup.assists`. Ranked runs ignore it
    /// (`RunSetup` forces `DrivingAssists.rankedDefault`). Settings shows `assists.preset` (Full/Some/Off).
    public var assists: DrivingAssists

    public init(reduceMotion: Bool, hapticsEnabled: Bool, colourBlindMode: String, controlScale: Double,
                musicVolume: Double, effectsVolume: Double, graphicsQuality: GraphicsQuality = .automatic,
                steeringPreset: SteeringPreset = .standard, assists: DrivingAssists = PlayerSettings.defaultAssists) {
        self.reduceMotion = reduceMotion; self.hapticsEnabled = hapticsEnabled; self.colourBlindMode = colourBlindMode
        self.controlScale = controlScale; self.musicVolume = musicVolume; self.effectsVolume = effectsVolume
        self.graphicsQuality = graphicsQuality; self.steeringPreset = steeringPreset; self.assists = assists
    }

    /// GDD 12: assists default to "Full" (`controls.json: assistsSetting.default` = "casual").
    public static let defaultAssists = DrivingAssists.Preset.casual.assists

    public static let defaults = PlayerSettings(reduceMotion: false, hapticsEnabled: true, colourBlindMode: "off",
                                                controlScale: 1, musicVolume: 0.8, effectsVolume: 1)

    private enum CodingKeys: String, CodingKey {
        case reduceMotion, hapticsEnabled, colourBlindMode, controlScale, musicVolume, effectsVolume
        case graphicsQuality, steeringPreset, assists
    }

    /// The v2 keys are lenient: a missing, malformed or unknown value (for example `"graphicsQuality":"ultra"`, or an
    /// assist level `"max"` from a newer build) decodes to that field's default instead of throwing. A throw here
    /// would make the whole `SaveGame` unreadable, the player would get a fresh save, and the next save would wipe
    /// their Coins, cars and bests (T-122 security fix, D-A30). A bad nested value inside `assists` resets the
    /// whole `assists` field to `defaultAssists`, not one level.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        self.init(reduceMotion: try c.decode(Bool.self, forKey: .reduceMotion),
                  hapticsEnabled: try c.decode(Bool.self, forKey: .hapticsEnabled),
                  colourBlindMode: try c.decode(String.self, forKey: .colourBlindMode),
                  controlScale: try c.decode(Double.self, forKey: .controlScale),
                  musicVolume: try c.decode(Double.self, forKey: .musicVolume),
                  effectsVolume: try c.decode(Double.self, forKey: .effectsVolume),
                  graphicsQuality: (try? c.decodeIfPresent(GraphicsQuality.self, forKey: .graphicsQuality)) ?? .automatic,
                  steeringPreset: (try? c.decodeIfPresent(SteeringPreset.self, forKey: .steeringPreset)) ?? .standard,
                  assists: (try? c.decodeIfPresent(DrivingAssists.self, forKey: .assists)) ?? Self.defaultAssists)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(reduceMotion, forKey: .reduceMotion)
        try c.encode(hapticsEnabled, forKey: .hapticsEnabled)
        try c.encode(colourBlindMode, forKey: .colourBlindMode)
        try c.encode(controlScale, forKey: .controlScale)
        try c.encode(musicVolume, forKey: .musicVolume)
        try c.encode(effectsVolume, forKey: .effectsVolume)
        if graphicsQuality != .automatic { try c.encode(graphicsQuality, forKey: .graphicsQuality) }
        if steeringPreset != .standard { try c.encode(steeringPreset, forKey: .steeringPreset) }
        if assists != Self.defaultAssists { try c.encode(assists, forKey: .assists) }
    }
}

/// The graphics setting (T-122 C10). `automatic` = the device's tier (A17 Pro and later High, else Low), dropping a
/// tier under thermal pressure; `low`/`high` pin the starting tier (thermal pressure may still drop it).
/// Mapped to GameWorld's `RenderQuality` by `RenderQuality.resolve`.
public enum GraphicsQuality: String, Hashable, Codable, Sendable, CaseIterable {
    case automatic, low, high
}

/// Steering scheme and sensitivity (T-122 C10). Values are names and numbers from `controls.json`: `scheme` is
/// one of `schemes` ("dragSteer", "buttonSteer", "tilt"), `sensitivity` one of `steeringM2.sensitivityOptions`
/// (divides the full-lock drag distance and tilt angle). Kept as tuning names, not an enum, so the designer can
/// add a scheme or option without a contract change; GameServices repairs unknown values to `.standard`.
public struct SteeringPreset: Hashable, Codable, Sendable {
    public var scheme: String
    public var sensitivity: Double
    public init(scheme: String, sensitivity: Double) { self.scheme = scheme; self.sensitivity = sensitivity }
    /// `controls.json` defaults: `defaultScheme` "dragSteer", `steeringM2.defaultSensitivity` 1.0.
    public static let standard = SteeringPreset(scheme: "dragSteer", sensitivity: 1)
}
