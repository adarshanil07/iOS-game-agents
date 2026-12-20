// Owner: technical-architect (contract). Do not edit; ask the architect.
import Foundation

/// A typed view of one `data/tuning/*.json` file. Each module declares the structs for the files it reads
/// (GameCore: world, cars, traffic, scoring, enforcement, police, modes, boost, economy, progression;
/// GameWorld: view_camera; GameUI: hud, controls, tutorial; GameServices: feel). Keys starting with `_`
/// are designer notes and are ignored. Field names match the JSON keys exactly.
///
/// Rule: every gameplay number comes from these files. No literals for speeds, costs, timers or prices
/// in code (reviewers reject them).
public protocol TuningFile: Decodable, Sendable {
    /// File name inside the tuning directory, e.g. "world.json".
    static var fileName: String { get }
}

/// Where tuning (and route) JSON is read from.
public struct DataSource: Sendable {
    private let readFile: @Sendable (String) throws -> Data

    public init(read: @escaping @Sendable (String) throws -> Data) { self.readFile = read }

    /// A directory on disk, e.g. `<repo>/data/tuning` in tests and the playtest harness.
    public static func directory(_ url: URL) -> DataSource {
        DataSource { name in
            let fileURL = url.appending(path: name)
            guard FileManager.default.fileExists(atPath: fileURL.path(percentEncoded: false)) else {
                throw DataError.missingFile(name)
            }
            return try Data(contentsOf: fileURL)
        }
    }

    /// In-memory files, for unit tests with hand-written tuning.
    public static func inMemory(_ files: [String: Data]) -> DataSource {
        DataSource { name in
            guard let data = files[name] else { throw DataError.missingFile(name) }
            return data
        }
    }

    public func read(_ name: String) throws -> Data { try readFile(name) }
}

public enum DataError: Error, Hashable, Sendable, CustomStringConvertible {
    case missingFile(String)
    case invalid(file: String, reason: String)
    case unsupportedFormatVersion(file: String, found: Int, supported: Int)

    public var description: String {
        switch self {
        case .missingFile(let f): "missing data file \(f)"
        case .invalid(let f, let r): "invalid data file \(f): \(r)"
        case .unsupportedFormatVersion(let f, let found, let supported): "\(f): format \(found), supported \(supported)"
        }
    }
}

/// The one typed loader for `data/tuning/` (and the route files). Decoding failures name the file and the
/// key path, so a designer's typo fails a test with a readable message instead of a silent default.
public struct TuningLoader: Sendable {
    public let source: DataSource
    public init(source: DataSource) { self.source = source }

    public func load<T: TuningFile>(_ type: T.Type) throws -> T {
        try decode(T.self, from: T.fileName)
    }

    /// Loads `<sectionId>.route.json` from a routes source. Accepts every version in
    /// `RouteSectionData.supportedFormatVersions` (1 and 2 during M2); the error names the current version.
    public func loadRoute(_ section: SectionID) throws -> RouteSectionData {
        let file = "\(section.rawValue).route.json"
        let route = try decode(RouteSectionData.self, from: file)
        guard RouteSectionData.supportedFormatVersions.contains(route.formatVersion) else {
            throw DataError.unsupportedFormatVersion(file: file, found: route.formatVersion,
                                                     supported: RouteSectionData.currentFormatVersion)
        }
        return route
    }

    private func decode<T: Decodable>(_ type: T.Type, from file: String) throws -> T {
        let data = try source.read(file)
        do {
            return try JSONDecoder().decode(T.self, from: data)
        } catch let DecodingError.keyNotFound(key, ctx) {
            throw DataError.invalid(file: file, reason: "missing key \(Self.path(ctx.codingPath + [key]))")
        } catch let DecodingError.typeMismatch(_, ctx), let DecodingError.valueNotFound(_, ctx) {
            throw DataError.invalid(file: file, reason: "wrong type at \(Self.path(ctx.codingPath)): \(ctx.debugDescription)")
        } catch let DecodingError.dataCorrupted(ctx) {
            throw DataError.invalid(file: file, reason: "corrupted at \(Self.path(ctx.codingPath)): \(ctx.debugDescription)")
        }
    }

    private static func path(_ keys: [any CodingKey]) -> String {
        keys.map { $0.intValue.map { "[\($0)]" } ?? $0.stringValue }.joined(separator: ".")
    }
}
