// Owner: technical-architect (contract). Do not edit; ask the architect.
import Foundation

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
    public private(set) var runs: [Run]

    public init(setup: RunSetup, tickRate: TickRate, dataFingerprint: UInt64) {
        self.setup = setup; self.tickRate = tickRate; self.dataFingerprint = dataFingerprint; self.runs = []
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
    public init(setup: RunSetup, tickRate: TickRate, finalSeconds: Double, samples: [Sample]) {
        self.setup = setup; self.tickRate = tickRate; self.finalSeconds = finalSeconds; self.samples = samples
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
