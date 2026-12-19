// Owner: technical-architect (contract). Do not edit; ask the architect.

/// Declares a strongly typed string identifier. Ids come from data files (`data/levels`, `data/tuning`,
/// built route files) so they are strings, stable across builds, and safe to store in saves.
public protocol StringIdentifier: RawRepresentable, Hashable, Codable, Sendable, Comparable,
    CustomStringConvertible, ExpressibleByStringLiteral where RawValue == String {
    init(_ rawValue: String)
}

extension StringIdentifier {
    public init(rawValue: String) { self.init(rawValue) }
    public init(stringLiteral value: String) { self.init(value) }
    public var description: String { rawValue }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }

    /// Encoded as a plain JSON string (`"r1s1"`), never `{"rawValue":"r1s1"}`, so data files and saves
    /// stay hand-writable. Pinned by `CoreContractsTests.IdentifierCodingTests`.
    public init(from decoder: any Decoder) throws {
        self.init(try decoder.singleValueContainer().decode(String.self))
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// Route id, e.g. "r1".
public struct RouteID: StringIdentifier { public let rawValue: String; public init(_ rawValue: String) { self.rawValue = rawValue } }
/// Section id, e.g. "r1s1". The unit a run, a leaderboard and a route file are built around.
public struct SectionID: StringIdentifier { public let rawValue: String; public init(_ rawValue: String) { self.rawValue = rawValue } }
/// Player car id from `cars.json`, e.g. "nippy".
public struct CarID: StringIdentifier { public let rawValue: String; public init(_ rawValue: String) { self.rawValue = rawValue } }
/// Enforcement camera id from level data, e.g. "r1s1_cam1".
public struct CameraID: StringIdentifier { public let rawValue: String; public init(_ rawValue: String) { self.rawValue = rawValue } }
/// Road (one directed carriageway piece) id inside a route file.
public struct RoadID: StringIdentifier { public let rawValue: String; public init(_ rawValue: String) { self.rawValue = rawValue } }
/// Junction id inside a route file.
public struct JunctionID: StringIdentifier { public let rawValue: String; public init(_ rawValue: String) { self.rawValue = rawValue } }
/// Traffic signal (one controlled stop line group) id inside a route file.
public struct SignalID: StringIdentifier { public let rawValue: String; public init(_ rawValue: String) { self.rawValue = rawValue } }
/// Building id inside a route file.
public struct BuildingID: StringIdentifier { public let rawValue: String; public init(_ rawValue: String) { self.rawValue = rawValue } }
/// Shop slot id from level data, e.g. "r1s1_shop03". Points at a spin-off, never at a real shop name.
public struct ShopSlotID: StringIdentifier { public let rawValue: String; public init(_ rawValue: String) { self.rawValue = rawValue } }
/// Spin-off id from `data/levels/routes.json`, e.g. "so_c01".
public struct SpinOffID: StringIdentifier { public let rawValue: String; public init(_ rawValue: String) { self.rawValue = rawValue } }

/// Runtime id of a simulated vehicle (player, traffic, police). Unique within one run, never reused in it.
/// Allocated in spawn order, so it is deterministic for a given seed and input log.
public struct VehicleID: Hashable, Codable, Sendable, Comparable, CustomStringConvertible {
    public let rawValue: UInt32
    public init(_ rawValue: UInt32) { self.rawValue = rawValue }
    /// The player's car is always id 0.
    public static let player = VehicleID(0)
    public static func < (lhs: VehicleID, rhs: VehicleID) -> Bool { lhs.rawValue < rhs.rawValue }
    public var description: String { "v\(rawValue)" }
    /// Encoded as a plain JSON number.
    public init(from decoder: any Decoder) throws { rawValue = try decoder.singleValueContainer().decode(UInt32.self) }
    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}

/// A lane on a road: lane 0 is the left-most lane in the road's direction of travel (UK: the slow lane).
public struct LaneRef: Hashable, Codable, Sendable {
    public var road: RoadID
    public var lane: Int
    public init(road: RoadID, lane: Int) { self.road = road; self.lane = lane }
}
