// Owner: technical-architect (contract). Do not edit; ask the architect.

/// Game modes (GDD 4.8). Display names come from `modes.json: modeNames`, never from these case names.
public enum GameMode: String, Hashable, Codable, Sendable, CaseIterable {
    case timeTrial, shakeTheTail, cleanLicence, freeRoam
}

/// Everything that defines a run, apart from tuning and route data. Stored with run records and ghosts,
/// and sent to peers in Drive Together, so it must stay Codable and small.
public struct RunSetup: Hashable, Codable, Sendable {
    public var mode: GameMode
    /// One section, or several in route order for a full-route run.
    public var sections: [SectionID]
    public var car: CarID
    /// Ranked runs use `cars.json: rankedTuning` (equal tuning). Always false when
    /// `FeatureFlags.competitiveFeaturesEnabled` is false.
    public var ranked: Bool
    /// The run seed (GDD 4.11): the section `trafficSeed` for Time Trial, otherwise a stored random UInt64.
    public var seed: UInt64
    /// In-game clock used for bus-lane hours and signal plans (`world.json: gameClock`); never the device clock.
    public var gameClock: GameClock

    public init(mode: GameMode, sections: [SectionID], car: CarID, ranked: Bool, seed: UInt64, gameClock: GameClock) {
        self.mode = mode
        self.sections = sections
        self.car = car
        self.ranked = ranked
        self.seed = seed
        self.gameClock = gameClock
    }
}

/// Fixed in-world time of day (daytime, dry, v1). Seconds since local midnight plus weekday (1 = Monday).
public struct GameClock: Hashable, Codable, Sendable {
    public var weekday: Int
    public var secondsSinceMidnight: Double
    public init(weekday: Int, secondsSinceMidnight: Double) {
        self.weekday = weekday
        self.secondsSinceMidnight = secondsSinceMidnight
    }
}
