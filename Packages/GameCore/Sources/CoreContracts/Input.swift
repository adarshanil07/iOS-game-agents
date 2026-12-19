// Owner: technical-architect (contract). Do not edit; ask the architect.

/// One tick of player input, already processed from touches (dead zone, return-to-centre,
/// `controls.json`) by GameUI.
///
/// Values are **quantised** so an input log replays bit-exactly and stays small:
/// steer in 1/127 steps, pedals in 1/255 steps. Build it with `init(steer:throttle:brake:...)`;
/// the stored integers are what the simulation and the input log see.
public struct PlayerInput: Hashable, Codable, Sendable {
    /// -127 (full left) ... +127 (full right).
    public var steerQ: Int8
    /// 0 ... 255.
    public var throttleQ: UInt8
    /// 0 ... 255. Held while stopped = reverse (rules in GameCore, `controls.json: reverse`).
    public var brakeQ: UInt8
    /// Edge-triggered buttons, true for exactly one tick.
    public var buttons: Buttons

    public struct Buttons: OptionSet, Hashable, Codable, Sendable {
        public let rawValue: UInt8
        public init(rawValue: UInt8) { self.rawValue = rawValue }
        public static let boost = Buttons(rawValue: 1 << 0)
        /// Player tapped "Reset" (R-DRV-6).
        public static let reset = Buttons(rawValue: 1 << 1)
        /// Every defined button. Adding a button is a contract change.
        public static let all: Buttons = [.boost, .reset]
    }

    public static let neutral = PlayerInput(steerQ: 0, throttleQ: 0, brakeQ: 0, buttons: [])

    public init(steerQ: Int8, throttleQ: UInt8, brakeQ: UInt8, buttons: Buttons) {
        self.steerQ = max(steerQ, -127)
        self.throttleQ = throttleQ
        self.brakeQ = brakeQ
        self.buttons = buttons
    }

    /// steer -1...1 (right positive), throttle and brake 0...1. Out-of-range values are clamped.
    public init(steer: Double, throttle: Double, brake: Double, buttons: Buttons = []) {
        func clamp(_ v: Double, _ lo: Double, _ hi: Double) -> Double { v.isNaN ? 0 : min(max(v, lo), hi) }
        self.init(
            steerQ: Int8(clamp(steer, -1, 1) * 127),
            throttleQ: UInt8(clamp(throttle, 0, 1) * 255),
            brakeQ: UInt8(clamp(brake, 0, 1) * 255),
            buttons: buttons
        )
    }

    private enum CodingKeys: String, CodingKey { case steerQ, throttleQ, brakeQ, buttons }

    /// Decoding goes through the clamping initialiser, so a replay file or peer message can never carry a
    /// value `init` would not produce (steer -128). Unknown button bits are rejected: they would mean a
    /// newer or tampered log.
    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let buttons = try c.decode(Buttons.self, forKey: .buttons)
        guard buttons.isSubset(of: Buttons.all) else {
            throw DecodingError.dataCorruptedError(forKey: .buttons, in: c,
                                                   debugDescription: "unknown button bits \(buttons.rawValue)")
        }
        self.init(steerQ: try c.decode(Int8.self, forKey: .steerQ), throttleQ: try c.decode(UInt8.self, forKey: .throttleQ),
                  brakeQ: try c.decode(UInt8.self, forKey: .brakeQ), buttons: buttons)
    }

    public var steer: Double { Double(steerQ) / 127 }
    public var throttle: Double { Double(throttleQ) / 255 }
    public var brake: Double { Double(brakeQ) / 255 }
}
