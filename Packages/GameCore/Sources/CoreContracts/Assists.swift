// Owner: technical-architect (contract, T-093 C4). Do not edit; ask the architect.

/// Driving assists chosen for a run (the "forgiving" half of arcade-realistic handling). Stored in `RunSetup`, so
/// a replay re-simulates with the same assists. Levels are names only: what each level does is tuning
/// (`AssistTuning`), so the designer balances them in JSON.
public struct DrivingAssists: Hashable, Codable, Sendable {
    public enum Level: String, Hashable, Codable, Sendable, CaseIterable, Comparable {
        case off, low, medium, high

        public static func < (a: Level, b: Level) -> Bool { a.order < b.order }
        private var order: Int {
            switch self {
            case .off: 0
            case .low: 1
            case .medium: 2
            case .high: 3
            }
        }
    }

    /// Reduces steer as front slip nears the tyre's peak (stops the front washing out).
    public var steering: Level
    /// Blends yaw rate towards the yaw the driver asks for (catches spins). `off` = raw physics.
    public var stability: Level
    /// Limits driven-wheel spin under throttle.
    public var traction: Level
    /// Anti-lock brakes: limits wheel lock under braking.
    public var abs: Level
    /// Adds opposite lock automatically while the rear slides (helps hold a drift).
    public var counterSteer: Level

    public init(steering: Level, stability: Level, traction: Level, abs: Level, counterSteer: Level) {
        self.steering = steering; self.stability = stability; self.traction = traction; self.abs = abs
        self.counterSteer = counterSteer
    }

    /// New runs use this unless the player changes it in Settings.
    public static let standard = DrivingAssists(steering: .medium, stability: .medium, traction: .medium, abs: .high,
                                                counterSteer: .medium)
    /// Ranked runs always use this set, whatever the player chose, so ranked times are comparable (T-092 C4).
    /// Equal to `standard`, so a ranked `RunSetup` encodes exactly as before assists existed.
    public static let rankedDefault = standard
    /// Everything off: raw physics, for skilled players and tests.
    public static let off = DrivingAssists(steering: .off, stability: .off, traction: .off, abs: .off, counterSteer: .off)
}

extension DrivingAssists {
    /// The three choices Settings offers (GDD 12 "Driving assists: Full / Some / Off", T-122 C10). Raw values are
    /// the names in `controls.json: assistsSetting.options`. A preset is only a name for a set of levels; what a
    /// level does is `AssistTuning`.
    public enum Preset: String, Hashable, Codable, Sendable, CaseIterable {
        /// "Full": every assist high.
        case casual
        /// "Some": `DrivingAssists.standard`.
        case standard
        /// "Off": `DrivingAssists.off`.
        case pro

        public var assists: DrivingAssists {
            switch self {
            case .casual: DrivingAssists(steering: .high, stability: .high, traction: .high, abs: .high, counterSteer: .high)
            case .standard: .standard
            case .pro: .off
            }
        }
    }

    public init(preset: Preset) { self = preset.assists }

    /// The preset these levels equal, or nil for a custom mix (Settings shows "Custom").
    public var preset: Preset? { Preset.allCases.first { $0.assists == self } }
}

/// Strength of each assist level, 0 = no effect, 1 = full effect. GameCore reads it from tuning (key `assists` in
/// `controls.json`, game-designer); every key is optional and falls back to `defaultStrengths`.
///
/// JSON shape: `{ "steering": { "off": 0, "low": 0.3, "medium": 0.6, "high": 0.9 }, "stability": {...}, ... }`.
public struct AssistTuning: Hashable, Decodable, Sendable {
    public typealias Table = [DrivingAssists.Level: Double]

    public var steering: Table
    public var stability: Table
    public var traction: Table
    public var abs: Table
    public var counterSteer: Table

    public static let defaultStrengths: Table = [.off: 0, .low: 0.3, .medium: 0.6, .high: 0.9]

    public init(steering: Table = AssistTuning.defaultStrengths, stability: Table = AssistTuning.defaultStrengths,
                traction: Table = AssistTuning.defaultStrengths, abs: Table = AssistTuning.defaultStrengths,
                counterSteer: Table = AssistTuning.defaultStrengths) {
        self.steering = steering; self.stability = stability; self.traction = traction; self.abs = abs
        self.counterSteer = counterSteer
    }

    /// Strength of `level` in `table`, falling back to the default table; clamped to 0...1.
    public static func strength(_ level: DrivingAssists.Level, in table: Table) -> Double {
        min(max(table[level] ?? defaultStrengths[level] ?? 0, 0), 1)
    }

    private enum CodingKeys: String, CodingKey { case steering, stability, traction, abs, counterSteer }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        func table(_ key: CodingKeys) throws -> Table {
            guard let raw = try c.decodeIfPresent([String: Double].self, forKey: key) else { return Self.defaultStrengths }
            var out = Self.defaultStrengths
            for (name, value) in raw.sorted(by: { $0.key < $1.key }) {
                guard let level = DrivingAssists.Level(rawValue: name), value.isFinite, (0...1).contains(value) else {
                    throw DecodingError.dataCorruptedError(forKey: key, in: c,
                                                           debugDescription: "bad assist level \(name) = \(value)")
                }
                out[level] = value
            }
            return out
        }
        self.init(steering: try table(.steering), stability: try table(.stability), traction: try table(.traction),
                  abs: try table(.abs), counterSteer: try table(.counterSteer))
    }
}
