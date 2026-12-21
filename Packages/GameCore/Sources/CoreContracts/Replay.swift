// Owner: technical-architect (contract). Do not edit; ask the architect.
import Foundation

/// Version of the physics and rules that turn inputs into states (T-093 C9). An `InputLog` only re-simulates on
/// the version that recorded it: M1 inputs would drive differently on the M2 dynamic model. Bumped by the
/// architect when a GameCore change alters what any input sequence produces (the driving task asks for it).
public enum SimulationVersion {
    /// M1 kinematic driving (vertical slice). Logs and ghosts written before the field existed decode as this.
    public static let m1 = 1
    /// M2 single-track dynamic model (T-095, D-A24).
    public static let m2 = 2
    /// The version this build simulates.
    public static let current = m2
}

/// Why a stored `InputLog` cannot be re-simulated by this build. Callers treat it as "skip / not verifiable",
/// never as corrupt data: the log stays stored unchanged (D-A25).
public enum ResimulationRefusal: Error, Hashable, Sendable {
    /// Recorded on other physics (`recorded` != `SimulationVersion.current`).
    case simulationVersion(recorded: Int, current: Int)
}

/// A run's inputs, run-length encoded. With the `RunSetup` (seed) and the same tuning + route data, a
/// `GameSimulation` replays the run exactly. Used for QA replay tests, leaderboard plausibility checks
/// (docs/SECURITY.md §6) and, later, Drive Together resync.
public struct InputLog: Hashable, Codable, Sendable {
    public struct Run: Hashable, Codable, Sendable {
        public var input: PlayerInput
        public var ticks: UInt32
        public init(input: PlayerInput, ticks: UInt32) { self.input = input; self.ticks = ticks }
    }
    public var setup: RunSetup
    public var tickRate: TickRate
    /// Fingerprints of tuning and route files the run used; a replay with different data is rejected.
    public var dataFingerprint: UInt64
    /// `SimulationVersion` that recorded the log. Absent in the JSON = `SimulationVersion.m1`; written only when it
    /// differs from m1, so M1 logs encode exactly as before.
    public var simulationVersion: Int
    public private(set) var runs: [Run]

    public init(setup: RunSetup, tickRate: TickRate, dataFingerprint: UInt64,
                simulationVersion: Int = SimulationVersion.current) {
        self.setup = setup; self.tickRate = tickRate; self.dataFingerprint = dataFingerprint
        self.simulationVersion = simulationVersion; self.runs = []
    }

    /// False when the log was recorded on other physics: callers must not re-simulate it (replay tests skip it,
    /// leaderboard plausibility rejects it).
    public var canResimulate: Bool { simulationVersion == SimulationVersion.current }

    /// The inputs to re-simulate, or a typed refusal when the log was recorded on other physics. The one place
    /// replay tests, the playtest harness and leaderboard plausibility should get inputs from a stored log.
    public func inputsForResimulation() throws(ResimulationRefusal) -> [PlayerInput] {
        guard canResimulate else {
            throw .simulationVersion(recorded: simulationVersion, current: SimulationVersion.current)
        }
        return expanded()
    }

    private enum CodingKeys: String, CodingKey { case setup, tickRate, dataFingerprint, simulationVersion, runs }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        setup = try c.decode(RunSetup.self, forKey: .setup)
        tickRate = try c.decode(TickRate.self, forKey: .tickRate)
        dataFingerprint = try c.decode(UInt64.self, forKey: .dataFingerprint)
        simulationVersion = try c.decodeIfPresent(Int.self, forKey: .simulationVersion) ?? SimulationVersion.m1
        runs = try c.decode([Run].self, forKey: .runs)
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(setup, forKey: .setup)
        try c.encode(tickRate, forKey: .tickRate)
        try c.encode(dataFingerprint, forKey: .dataFingerprint)
        if simulationVersion != SimulationVersion.m1 { try c.encode(simulationVersion, forKey: .simulationVersion) }
        try c.encode(runs, forKey: .runs)
    }

    public mutating func append(_ input: PlayerInput) {
        if let last = runs.last, last.input == input, last.ticks < UInt32.max {
            runs[runs.count - 1].ticks += 1
        } else {
            runs.append(Run(input: input, ticks: 1))
        }
    }

    public var tickCount: Int { runs.reduce(0) { $0 + Int($1.ticks) } }

    /// Inputs in tick order.
    public func expanded() -> [PlayerInput] {
        runs.flatMap { Array(repeating: $0.input, count: Int($0.ticks)) }
    }
}

/// Ghost playback track: sampled player poses (`modes.json: ghost`, default 10 Hz). Ghosts play back
/// poses, not re-simulation, so they stay valid after small tuning changes; the input log is kept for
/// verification.
public struct GhostTrack: Hashable, Codable, Sendable {
    public struct Sample: Hashable, Codable, Sendable {
        public var tick: UInt32
        public var x: Float, y: Float, z: Float
        public var yaw: Float
        public init(tick: UInt32, pose: Pose) {
            self.tick = tick
            x = Float(pose.position.x); y = Float(pose.position.y); z = Float(pose.position.z); yaw = Float(pose.yaw)
        }
    }
    public var setup: RunSetup
    public var tickRate: TickRate
    public var finalSeconds: Double
    public var samples: [Sample]
    /// `SimulationVersion` that recorded the ghost (same encoding rule as `InputLog.simulationVersion`). A ghost
    /// from older physics still plays back (poses), but GameUI labels it "older physics" and it is never used
    /// for plausibility checks.
    public var simulationVersion: Int
    public init(setup: RunSetup, tickRate: TickRate, finalSeconds: Double, samples: [Sample],
                simulationVersion: Int = SimulationVersion.current) {
        self.setup = setup; self.tickRate = tickRate; self.finalSeconds = finalSeconds; self.samples = samples
        self.simulationVersion = simulationVersion
    }

    /// True when the ghost was driven on the physics this build runs.
    public var isCurrentPhysics: Bool { simulationVersion == SimulationVersion.current }

    private enum CodingKeys: String, CodingKey { case setup, tickRate, finalSeconds, samples, simulationVersion }

    public init(from decoder: any Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        setup = try c.decode(RunSetup.self, forKey: .setup)
        tickRate = try c.decode(TickRate.self, forKey: .tickRate)
        finalSeconds = try c.decode(Double.self, forKey: .finalSeconds)
        samples = try c.decode([Sample].self, forKey: .samples)
        simulationVersion = try c.decodeIfPresent(Int.self, forKey: .simulationVersion) ?? SimulationVersion.m1
    }

    public func encode(to encoder: any Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(setup, forKey: .setup)
        try c.encode(tickRate, forKey: .tickRate)
        try c.encode(finalSeconds, forKey: .finalSeconds)
        try c.encode(samples, forKey: .samples)
        if simulationVersion != SimulationVersion.m1 { try c.encode(simulationVersion, forKey: .simulationVersion) }
    }
    /// Van placement seed of the recorded run (stored in `setup`; see `RunSetup.vanSeed`).
    public var vanSeed: UInt64 { setup.vanSeed }
}

/// Deterministic fingerprint of any Codable value (sorted-key JSON, FNV-1a 64). Use it, never
/// `hashValue` (Swift's hasher is randomly seeded per process), to compare states across runs/devices.
///
/// Fails closed: non-finite floats are encoded as the strings "inf", "-inf" and "nan" (so a NaN state still
/// gets a real digest), and any other encoding failure traps instead of returning a shared value such as 0,
/// which would make two different states compare equal. A pinned digest in `DigestTests` catches any
/// change to the encoding.
public enum Digest {
    public static func of<T: Encodable>(_ value: T) -> UInt64 {
        let data: Data
        do {
            data = try encoder.encode(value)
        } catch {
            preconditionFailure("Digest.of: \(T.self) failed to encode: \(error)")
        }
        return FNV1a64.hash(bytes: data)
    }

    private static var encoder: JSONEncoder {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        encoder.nonConformingFloatEncodingStrategy = .convertToString(
            positiveInfinity: "inf", negativeInfinity: "-inf", nan: "nan")
        return encoder
    }
}
