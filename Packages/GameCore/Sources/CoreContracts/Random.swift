// Owner: technical-architect (contract). Do not edit; ask the architect.

/// The only random number generator allowed in GameCore (GDD 4.11).
///
/// xoshiro256** seeded through SplitMix64. Same seed = same sequence on every device and OS version
/// (integer-only maths). Never use `SystemRandomNumberGenerator` or `Double.random(in:)` without passing
/// this generator.
///
/// Streams: each subsystem draws from its own stream forked from the run seed (`fork(_:)`), so a police
/// draw added in Shake the Tail never shifts the Time Trial traffic pattern for the same `trafficSeed`.
public struct SeededGenerator: RandomNumberGenerator, Sendable, Hashable, Codable {
    private var s0: UInt64
    private var s1: UInt64
    private var s2: UInt64
    private var s3: UInt64

    public init(seed: UInt64) {
        var sm = SplitMix64(state: seed)
        s0 = sm.next(); s1 = sm.next(); s2 = sm.next(); s3 = sm.next()
        if s0 | s1 | s2 | s3 == 0 { s0 = 0x9E37_79B9_7F4A_7C15 }
    }

    public mutating func next() -> UInt64 {
        let result = rotl(s1 &* 5, 7) &* 9
        let t = s1 << 17
        s2 ^= s0; s3 ^= s1; s1 ^= s2; s0 ^= s3
        s2 ^= t
        s3 = rotl(s3, 45)
        return result
    }

    /// An independent generator for one subsystem, derived from `seed` and the stream name only.
    public static func stream(_ stream: RandomStream, seed: UInt64) -> SeededGenerator {
        SeededGenerator(seed: seed ^ FNV1a64.hash(stream.rawValue))
    }

    /// Uniform `Double` in [0, 1) from the top 53 bits. Use this rather than `Double.random(in:using:)`
    /// in hot paths: it is guaranteed stable across Swift standard library versions.
    public mutating func nextUnitDouble() -> Double {
        Double(next() >> 11) * 0x1.0p-53
    }

    @inline(__always) private func rotl(_ x: UInt64, _ k: UInt64) -> UInt64 { (x << k) | (x >> (64 - k)) }
}

/// Named random streams. Adding a case is a contract change (it changes nothing for existing streams).
public enum RandomStream: String, Sendable, CaseIterable, Codable {
    case traffic, trafficLaneChange, signals, police, enforcement, surprises, cosmetic
}

struct SplitMix64 {
    var state: UInt64
    mutating func next() -> UInt64 {
        state &+= 0x9E37_79B9_7F4A_7C15
        var z = state
        z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
        z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
        return z ^ (z >> 31)
    }
}

/// FNV-1a 64-bit hash over UTF-8 bytes. Used for daily/weekly goal picks (`daily-yyyy-MM-dd`) and
/// stream derivation (GDD 4.11).
public enum FNV1a64 {
    public static func hash(_ string: String) -> UInt64 { hash(bytes: string.utf8) }

    public static func hash<S: Sequence>(bytes: S) -> UInt64 where S.Element == UInt8 {
        var h: UInt64 = 0xcbf2_9ce4_8422_2325
        for byte in bytes {
            h ^= UInt64(byte)
            h = h &* 0x0000_0100_0000_01B3
        }
        return h
    }
}
