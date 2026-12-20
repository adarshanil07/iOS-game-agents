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
    /// Seeds traffic (and everything else random) but never the mobile van.
    public var seed: UInt64
    /// Seed for mobile-van placement only (GDD 4.6.1, `enforcement.json: mobileVan.vanSeedSource`,
    /// docs/SECURITY.md rule 8). The van generator is seeded with `vanSeed ^ placementSeedSalt`, so it never
    /// shifts traffic draws. Whoever starts the run picks it, because GameCore never draws system randomness:
    /// - Time Trial: a fresh random UInt64 drawn at run start. Never the `trafficSeed`, so the van spot
    ///   changes from run to run while traffic stays the same.
    /// - Clean Licence and other modes: equal to `seed` (the default).
    /// - First run: ignored; the van sits at `firstRunCandidateId`.
    /// Stored with the run (and so with `RunResult.setup` and `GhostTrack.setup`), so replays are exact.
    public var vanSeed: UInt64
    /// In-game clock used for bus-lane hours and signal plans (`world.json: gameClock`); never the device clock.
    public var gameClock: GameClock
    /// Driving assists the player chose (T-093 C4). Ranked runs store `.rankedDefault`; GameCore reads
    /// `effectiveAssists`, never this field directly.
    public var assists: DrivingAssists

    /// `vanSeed` defaults to `seed` (right for Clean Licence). Time Trial callers must pass a fresh random value.
    /// `assists` defaults to `.standard`; a ranked setup always gets `.rankedDefault`.
    public init(mode: GameMode, sections: [SectionID], car: CarID, ranked: Bool, seed: UInt64, gameClock: GameClock,
                vanSeed: UInt64? = nil, assists: DrivingAssists = .standard) {
        self.mode = mode
        self.sections = sections
        self.car = car
        self.ranked = ranked
        self.seed = seed
        self.gameClock = gameClock
        self.vanSeed = vanSeed ?? seed
        self.assists = ranked ? .rankedDefault : assists
    }

    /// The assists the simulation applies: `.rankedDefault` for ranked runs whatever `assists` says.
    public var effectiveAssists: DrivingAssists { ranked ? .rankedDefault : assists }

    private enum CodingKeys: String, CodingKey { case mode, sections, car, ranked, seed, gameClock, vanSeed, assists }

    /// Files written before `vanSeed` existed decode with `vanSeed = seed`; before `assists`, with `.standard`.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        mode = try c.decode(GameMode.self, forKey: .mode)
        sections = try c.decode([SectionID].self, forKey: .sections)
        car = try c.decode(CarID.self, forKey: .car)
        ranked = try c.decode(Bool.self, forKey: .ranked)
        seed = try c.decode(UInt64.self, forKey: .seed)
        gameClock = try c.decode(GameClock.self, forKey: .gameClock)
        vanSeed = try c.decodeIfPresent(UInt64.self, forKey: .vanSeed) ?? seed
        let stored = try c.decodeIfPresent(DrivingAssists.self, forKey: .assists) ?? .standard
        assists = ranked ? .rankedDefault : stored
    }

    /// `vanSeed` is written only when it differs from `seed`, and assists only when they differ from `.standard`,
    /// so the canonical encoding (and every `Digest` already stored for such a setup) is unchanged. Assists are
    /// written normalised (`effectiveAssists`): a ranked setup whose `assists` was mutated after init encodes,
    /// and so digests, exactly like an untouched one.
    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(mode, forKey: .mode)
        try c.encode(sections, forKey: .sections)
        try c.encode(car, forKey: .car)
        try c.encode(ranked, forKey: .ranked)
        try c.encode(seed, forKey: .seed)
        try c.encode(gameClock, forKey: .gameClock)
        if vanSeed != seed { try c.encode(vanSeed, forKey: .vanSeed) }
        if effectiveAssists != .standard { try c.encode(effectiveAssists, forKey: .assists) }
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
