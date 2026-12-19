// Owner: technical-architect (contract with docs/SECURITY.md 11b); QA runs it in CI on the built app too.
import Foundation

/// The internal list of real shop and brand names, and the optional real-to-spin-off mapping.
///
/// Lives only in the git-ignored `secrets/banned-names.txt` (docs/ARCHITECTURE.md §8): the repo is
/// public, and a public list mapping real shops to our spin-offs would be evidence of intent (R-07).
/// Format, one entry per line, UTF-8:
/// ```
/// # comment
/// Real Name
/// Real Name => Spin-off Name
/// ```
/// The part after `=>` is optional and is only used to rewrite road-sign `destination` text.
public struct BannedNames: Sendable {
    public static let defaultPath = "secrets/banned-names.txt"

    /// Real names, in file order.
    public let names: [String]
    /// Lower-cased real name -> spin-off display name.
    public let spinOffs: [String: String]
    private let pattern: NSRegularExpression

    public init(names: [String], spinOffs: [String: String] = [:]) throws {
        let cleaned = names.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }
        guard !cleaned.isEmpty else { throw AuditError.bannedListEmpty("<in memory>") }
        self.names = cleaned
        self.spinOffs = Dictionary(spinOffs.map { ($0.key.lowercased(), $0.value) }, uniquingKeysWith: { a, _ in a })
        // One alternation, longest first, so "Acme Extra" wins over "Acme". Matches only when not inside a
        // longer word: no letter or digit directly before or after (works for names like "A&Z" too, where
        // `\b` would fail next to "&").
        let alternation = cleaned.sorted { $0.count > $1.count }
            .map(NSRegularExpression.escapedPattern(for:)).joined(separator: "|")
        pattern = try NSRegularExpression(pattern: "(?i)(?<![\\p{L}\\p{N}])(?:\(alternation))(?![\\p{L}\\p{N}])")
    }

    /// Reads the list. Throws (never returns an empty list) if the file is missing, unreadable, not
    /// UTF-8 or has no names, so an audit can never pass by scanning against nothing.
    public static func load(path: String) throws -> BannedNames {
        let data: Data
        do { data = try Data(contentsOf: URL(fileURLWithPath: path)) } catch {
            throw AuditError.bannedListUnreadable(path)
        }
        guard let text = String(data: data, encoding: .utf8) else { throw AuditError.bannedListUnreadable(path) }
        var names: [String] = []
        var spinOffs: [String: String] = [:]
        for raw in text.split(whereSeparator: \.isNewline) {
            let line = raw.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            let parts = line.components(separatedBy: "=>").map { $0.trimmingCharacters(in: .whitespaces) }
            guard let real = parts.first, !real.isEmpty else { continue }
            names.append(real)
            if parts.count > 1, !parts[1].isEmpty { spinOffs[real] = parts[1] }
        }
        guard !names.isEmpty else { throw AuditError.bannedListEmpty(path) }
        return try BannedNames(names: names, spinOffs: spinOffs)
    }

    /// Banned names found in `text` (as written in the list), sorted, without duplicates.
    public func matches(in text: String) -> [String] {
        var found = Set<String>()
        let range = NSRange(text.startIndex..., in: text)
        pattern.enumerateMatches(in: text, range: range) { match, _, _ in
            guard let match, let r = Range(match.range, in: text) else { return }
            let hit = text[r].lowercased()
            // Report the list spelling; if case folding differs (e.g. "ß"), report the text as found.
            found.insert(names.first(where: { $0.lowercased() == hit }) ?? String(text[r]))
        }
        return found.sorted()
    }

    /// The spin-off name for a real name, if the list maps it.
    public func spinOff(for realName: String) -> String? { spinOffs[realName.lowercased()] }
}

public enum AuditError: Error, Equatable, CustomStringConvertible {
    case bannedListUnreadable(String)
    case bannedListEmpty(String)
    case noPaths
    case unreadable(String)
    case nothingScanned

    public var description: String {
        switch self {
        case .bannedListUnreadable(let p): "banned-name list \(p) is missing or unreadable"
        case .bannedListEmpty(let p): "banned-name list \(p) has no names"
        case .noPaths: "no paths to audit"
        case .unreadable(let p): "cannot read \(p)"
        case .nothingScanned: "the given paths contain no files"
        }
    }
}

/// Fails if any banned string (real shop/brand names from the internal list) appears in the given files.
/// Run on every file in `data/routes` and on the built `.app` bundle.
///
/// Fails closed: a missing or empty list, a path that does not exist or cannot be read, no paths, or
/// paths with no files are errors, never a pass. Directories (including `.app` bundles) are scanned
/// recursively, hidden files included. Every file is read as bytes and decoded leniently as UTF-8 and as
/// UTF-16 (both byte orders), so binary files, plists and compiled strings are scanned too.
///
/// What it does **not** catch (security-compliance and QA cover these by review):
/// - near-spellings, leetspeak, extra spaces or punctuation inside a name ("Acme" vs "Akme", "A c m e");
/// - names inside compressed data (`Assets.car`, LZFSE route copies, zip): audit the uncompressed sources;
/// - names drawn in images, textures, logos or 3D models;
/// - a list entry that is also an ordinary word: whole-word, case-insensitive matching will flag every use,
///   so keep the list to distinctive brand strings.
public enum NameAudit {
    public struct Hit: Sendable, Hashable { public var name: String; public var file: String }

    public struct Report: Sendable, Equatable {
        public var filesScanned: Int
        public var hits: [Hit]
    }

    /// Names found in one text.
    public static func scan(text: String, file: String, banned: BannedNames) -> [Hit] {
        banned.matches(in: text).map { Hit(name: $0, file: file) }
    }

    /// Names found in one file's bytes (UTF-8 and UTF-16 readings).
    public static func scan(data: Data, file: String, banned: BannedNames) -> [Hit] {
        var names = Set(banned.matches(in: String(decoding: data, as: UTF8.self)))
        if data.contains(0) {
            for bigEndian in [false, true] {
                let units = stride(from: 0, to: data.count - 1, by: 2).map { i -> UInt16 in
                    let a = UInt16(data[data.startIndex + i]), b = UInt16(data[data.startIndex + i + 1])
                    return bigEndian ? (a << 8 | b) : (b << 8 | a)
                }
                names.formUnion(banned.matches(in: String(decoding: units, as: UTF16.self)))
            }
        }
        return names.sorted().map { Hit(name: $0, file: file) }
    }

    /// Scans every file under `paths`. Throws `AuditError` instead of skipping anything it cannot read.
    public static func run(banned: BannedNames, paths: [String]) throws -> Report {
        guard !paths.isEmpty else { throw AuditError.noPaths }
        var files: [String] = []
        for path in paths { files += try regularFiles(under: path) }
        guard !files.isEmpty else { throw AuditError.nothingScanned }
        var hits: [Hit] = []
        for file in files {
            let data: Data
            do { data = try Data(contentsOf: URL(fileURLWithPath: file)) } catch { throw AuditError.unreadable(file) }
            hits += scan(data: data, file: file, banned: banned)
        }
        return Report(filesScanned: files.count, hits: hits)
    }

    /// Regular files at or under `path`, sorted. Symbolic links are followed for the top-level path only.
    static func regularFiles(under path: String) throws -> [String] {
        let fm = FileManager.default
        var isDirectory: ObjCBool = false
        guard fm.fileExists(atPath: path, isDirectory: &isDirectory) else { throw AuditError.unreadable(path) }
        guard isDirectory.boolValue else {
            guard fm.isReadableFile(atPath: path) else { throw AuditError.unreadable(path) }
            return [path]
        }
        let root = URL(fileURLWithPath: path).resolvingSymlinksInPath()
        let failed = FailedPaths()
        guard let walker = fm.enumerator(at: root, includingPropertiesForKeys: [.isRegularFileKey], options: [],
                                         errorHandler: { url, _ in failed.add(url.path); return true }) else {
            throw AuditError.unreadable(path)
        }
        var out: [String] = []
        for case let url as URL in walker {
            guard let values = try? url.resourceValues(forKeys: [.isRegularFileKey]) else {
                throw AuditError.unreadable(url.path)
            }
            if values.isRegularFile == true { out.append(url.path) }
        }
        if let first = failed.paths.first { throw AuditError.unreadable(first) }
        return out.sorted()
    }

    /// Collects enumeration errors from FileManager's synchronous error handler.
    private final class FailedPaths {
        var paths: [String] = []
        func add(_ path: String) { paths.append(path) }
    }
}
