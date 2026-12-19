// Owner: technical-architect (contract). Do not edit; ask the architect.

/// The player's saved progress (single local file, v1). Coins and XP change only through GameCore rules
/// (`Economy` in GameCore applies a `RunResult`); GameServices only stores and verifies this value.
/// Collections are arrays sorted by key so encoding is stable (checksums, diffs, tests).
public struct SaveGame: Hashable, Codable, Sendable {
    public static let currentVersion = 1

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

/// Player settings (slice: Reduce Motion, haptics, colour-blind HUD).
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
    public init(reduceMotion: Bool, hapticsEnabled: Bool, colourBlindMode: String, controlScale: Double,
                musicVolume: Double, effectsVolume: Double) {
        self.reduceMotion = reduceMotion; self.hapticsEnabled = hapticsEnabled; self.colourBlindMode = colourBlindMode
        self.controlScale = controlScale; self.musicVolume = musicVolume; self.effectsVolume = effectsVolume
    }
    public static let defaults = PlayerSettings(reduceMotion: false, hapticsEnabled: true, colourBlindMode: "off",
                                                controlScale: 1, musicVolume: 0.8, effectsVolume: 1)
}
