// Owner: technical-architect (contract with docs/SECURITY.md 11b); QA runs it in CI on the built app too.
import Foundation
import Compression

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
/// recursively, hidden files included. JPEG, PNG and KTX/KTX2 files are scanned by format: everything but
/// the compressed pixel data (`ImageMetadata`). Every other file is read as bytes and decoded leniently as
/// UTF-8 and UTF-16, so binary files, plists and compiled strings are scanned too.
///
/// What it does **not** catch (security-compliance and QA cover these by review):
/// - near-spellings, leetspeak, extra spaces or punctuation inside a name ("Acme" vs "Akme", "A c m e");
/// - names inside compressed data other than PNG zTXt/iTXt text (`Assets.car`, LZFSE route copies; zip is walked, see `ImageMetadata.zip`): audit the uncompressed sources;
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

    /// Names found in one file's bytes (UTF-8, and UTF-16 in both byte orders and both alignments).
    public static func scan(data: Data, file: String, banned: BannedNames) -> [Hit] {
        var names = Set(banned.matches(in: String(decoding: data, as: UTF8.self)))
        if data.contains(0) {
            let bytes = [UInt8](data)
            for start in 0...1 where bytes.count - start >= 2 {
                for bigEndian in [false, true] {
                    let units = stride(from: start, to: bytes.count - 1, by: 2).map { i -> UInt16 in
                        let a = UInt16(bytes[i]), b = UInt16(bytes[i + 1])
                        return bigEndian ? (a << 8 | b) : (b << 8 | a)
                    }
                    names.formUnion(banned.matches(in: String(decoding: units, as: UTF16.self)))
                }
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
            hits += scan(data: ImageMetadata.auditableBytes(of: data), file: file, banned: banned)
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

/// Picks the parts of an image file that can carry text, so the audit does not match random pixel bytes.
///
/// Recognised by magic bytes, not file extension. Anything not recognised (or that does not parse) is
/// returned whole or, for a recognised format that breaks off half way, as the metadata read so far plus
/// every byte from the break on: a malformed file can only get more scrutiny, never less.
/// Returned bytes are the concatenation of the text-bearing parts, separated by newlines.
enum ImageMetadata {
    static func auditableBytes(of data: Data, inflateCap: Int = 4 << 20, depth: Int = 0) -> Data {
        let b = [UInt8](data)
        if b.starts(with: [0x50, 0x4B, 0x03, 0x04]) { return Data(zip(b, inflateCap: inflateCap, depth: depth)) }
        if b.starts(with: [0xFF, 0xD8, 0xFF]) { return Data(jpeg(b)) }
        if b.starts(with: [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]) { return Data(png(b, inflateCap: inflateCap)) }
        if b.starts(with: [0xAB, 0x4B, 0x54, 0x58, 0x20, 0x31, 0x31, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A]) { return Data(ktx1(b)) }
        if b.starts(with: [0xAB, 0x4B, 0x54, 0x58, 0x20, 0x32, 0x30, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A]) { return Data(ktx2(b)) }
        if b.starts(with: [0x23, 0x3F]), b.count > 2, b[2] >= 0x20, b[2] < 0x7F { return Data(radiance(b)) }
        return data
    }

    private static let sep: [UInt8] = [0x0A]

    // MARK: JPEG

    /// Every segment except the SOS entropy-coded data (APPn, COM, DQT, DHT, SOF, DRI and so on), plus bytes after EOI.
    static func jpeg(_ b: [UInt8]) -> [UInt8] {
        var out: [UInt8] = []
        var i = 2
        while i < b.count {
            guard b[i] == 0xFF else { return out + sep + b[i...] }          // lost sync: scan the rest
            while i < b.count, b[i] == 0xFF { i += 1 }                       // fill bytes
            guard i < b.count else { return out }
            let m = b[i]; i += 1
            if m == 0xD9 { return out + sep + b[i...] }                      // EOI: trailing data is scanned
            if m == 0x01 || (0xD0...0xD8).contains(m) || m == 0x00 { continue }  // no length
            guard i + 2 <= b.count else { return out + sep + b[min(i, b.count)...] }
            let len = Int(b[i]) << 8 | Int(b[i + 1])
            guard len >= 2, i + len <= b.count else { return out + sep + b[i...] }   // bad length: scan the rest
            if m != 0xDA { out += sep + b[(i + 2)..<(i + len)] }
            i += len
            if m == 0xDA {                                                    // SOS: skip entropy-coded data
                // A real marker is FF followed by something other than 00 (stuffed byte), D0-D7 (restart) or FF (fill).
                let entropyStart = i
                while i + 1 < b.count {
                    let n = b[i + 1]
                    if b[i] == 0xFF, n != 0x00, n != 0xFF, !(0xD0...0xD7).contains(n) { break }
                    i += 1
                }
                if i + 1 >= b.count { return out + sep + b[min(entropyStart, b.count)...] }   // no EOI: scan it raw
            }
        }
        return out
    }

    // MARK: PNG

    static func png(_ b: [UInt8], inflateCap: Int = 4 << 20) -> [UInt8] {
        var out: [UInt8] = []
        var i = 8
        while i + 8 <= b.count {
            let len = Int(b[i]) << 24 | Int(b[i + 1]) << 16 | Int(b[i + 2]) << 8 | Int(b[i + 3])
            let type = String(decoding: b[(i + 4)..<(i + 8)], as: UTF8.self)
            let start = i + 8
            guard start + len <= b.count else { return out + sep + b[i...] }   // truncated or hostile length: scan the rest
            let body = Array(b[start..<(start + len)])
            switch type {
            case "IDAT", "fdAT", "IHDR", "PLTE": break
            case "IEND":                                  // everything after the first IEND is scanned raw
                let after = min(start + len + 4, b.count)
                return out + sep + b[after...]
            case "zTXt":                                  // keyword NUL method compressed-text
                if let z = body.firstIndex(of: 0), z + 2 <= body.count {
                    out += sep + body[..<z] + sep + (inflate(Array(body[(z + 2)...]), cap: inflateCap) ?? Array(body[(z + 2)...]))
                } else { out += sep + body }
            case "iTXt":                                  // keyword NUL flag method lang NUL translated NUL text
                out += sep + body                         // keyword, language tags and uncompressed text
                if let t = iTXtCompressedText(body, cap: inflateCap) { out += sep + t }
            default: out += sep + body                    // tEXt, eXIf, iCCP, tIME and any other ancillary chunk
            }
            i = start + len + 4                           // data + CRC
        }
        if i < b.count { out += sep + b[min(i, b.count)...] }   // no IEND: a partial chunk header
        return out
    }

    private static func iTXtCompressedText(_ body: [UInt8], cap: Int) -> [UInt8]? {
        guard let k = body.firstIndex(of: 0), k + 2 < body.count, body[k + 1] == 1 else { return nil }
        guard let l = body[(k + 3)...].firstIndex(of: 0), let t = body[(l + 1)...].firstIndex(of: 0), t + 1 <= body.count else { return nil }
        return inflate(Array(body[(t + 1)...]), cap: cap)
    }

    /// zlib stream (2-byte header, deflate, Adler-32) to bytes through a streaming decoder.
    /// nil if it does not inflate or would produce more than `cap` bytes; callers then scan the raw bytes.
    static func inflate(_ z: [UInt8], cap: Int) -> [UInt8]? {
        guard z.count > 2 else { return nil }
        let chunk = 64 * 1024
        let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: chunk)
        defer { dst.deallocate() }
        var stream = compression_stream(dst_ptr: dst, dst_size: chunk, src_ptr: UnsafePointer(dst), src_size: 0, state: nil)
        guard compression_stream_init(&stream, COMPRESSION_STREAM_DECODE, COMPRESSION_ZLIB) == COMPRESSION_STATUS_OK else { return nil }
        defer { compression_stream_destroy(&stream) }
        return z.withUnsafeBufferPointer { src -> [UInt8]? in
            guard let base = src.baseAddress else { return nil }
            stream.src_ptr = base + 2
            stream.src_size = src.count - 2
            var out: [UInt8] = []
            while true {
                stream.dst_ptr = dst
                stream.dst_size = chunk
                let before = stream.src_size
                let status = compression_stream_process(&stream, Int32(COMPRESSION_STREAM_FINALIZE.rawValue))
                let produced = chunk - stream.dst_size
                out += UnsafeBufferPointer(start: dst, count: produced)
                if out.count > cap { return nil }
                switch status {
                case COMPRESSION_STATUS_END: return out
                case COMPRESSION_STATUS_OK: if produced == 0, stream.src_size == before { return nil }
                default: return nil
                }
            }
        }
    }

    // MARK: ZIP / USDZ

    static let zipMaxEntries = 20_000
    static let zipMaxInflated = 64 << 20
    static let zipMaxDepth = 2

    private static func le(_ b: [UInt8], _ at: Int, _ n: Int) -> Int? {
        guard at >= 0, at + n <= b.count else { return nil }
        var v = 0
        for k in (0..<n).reversed() { v = v << 8 | Int(b[at + k]) }
        return v
    }

    /// Walks the zip by its End of Central Directory record and central directory. Every byte outside the entry
    /// data (local headers, names, extra fields, central directory, gaps, trailer) is scanned. Each entry's data is
    /// replaced by what its own format exposes (images by their parsers, anything else whole). Deflated entries are
    /// inflated up to a cap, else scanned as stored. Anything malformed, zip64, overlapping or too big: the whole
    /// file is scanned raw.
    static func zip(_ b: [UInt8], inflateCap: Int, depth: Int) -> [UInt8] {
        let recurse = depth < zipMaxDepth        // at the cap: entries are still inflated, then scanned raw, with no further zip walking
        // EOCD: signature 50 4B 05 06, in the last 22 + 65535 bytes.
        guard b.count >= 22 else { return b }
        var eocd: Int?
        var i = b.count - 22
        let lowest = max(0, b.count - 22 - 65535)
        while i >= lowest {
            if b[i] == 0x50, b[i + 1] == 0x4B, b[i + 2] == 0x05, b[i + 3] == 0x06,
               let cl = le(b, i + 20, 2), i + 22 + cl == b.count { eocd = i; break }
            i -= 1
        }
        guard let e = eocd, let count = le(b, e + 10, 2), let cdSize = le(b, e + 12, 4), let cdOff = le(b, e + 16, 4),
              count <= zipMaxEntries, count != 0xFFFF, cdSize != 0xFFFF_FFFF, cdOff != 0xFFFF_FFFF,
              cdOff >= 0, cdOff + cdSize <= e else { return b }
        struct Entry { var data: Range<Int>; var method: Int }
        var entries: [Entry] = []
        var p = cdOff
        for _ in 0..<count {
            guard let sig = le(b, p, 4), sig == 0x0201_4B50,
                  let method = le(b, p + 10, 2), let csize = le(b, p + 20, 4), let usize = le(b, p + 24, 4),
                  let nl = le(b, p + 28, 2), let xl = le(b, p + 30, 2), let cl = le(b, p + 32, 2),
                  let lho = le(b, p + 42, 4), csize != 0xFFFF_FFFF, usize != 0xFFFF_FFFF, lho != 0xFFFF_FFFF,
                  method == 0 || method == 8, method != 0 || csize == usize,
                  let lsig = le(b, lho, 4), lsig == 0x0403_4B50,
                  let lnl = le(b, lho + 26, 2), let lxl = le(b, lho + 28, 2) else { return b }
            let start = lho + 30 + lnl + lxl
            guard start >= 0, start + csize <= cdOff else { return b }
            entries.append(Entry(data: start..<(start + csize), method: method))
            p += 46 + nl + xl + cl
            guard p <= cdOff + cdSize else { return b }
        }
        var out: [UInt8] = []
        var pos = 0
        var budget = zipMaxInflated
        for en in entries.sorted(by: { $0.data.lowerBound < $1.data.lowerBound }) {
            guard en.data.lowerBound >= pos else { return b }        // overlapping entries
            out += sep + b[pos..<en.data.lowerBound]
            let body = Array(b[en.data])
            if en.method == 8 {
                if let plain = inflate([0, 0] + body, cap: min(inflateCap * 4, budget)) {
                    budget -= plain.count
                    let shown: [UInt8] = recurse ? [UInt8](auditableBytes(of: Data(plain), inflateCap: inflateCap, depth: depth + 1)) : plain
                    // The decoder buffers its input, so it cannot say where the stream ended. The entry's raw bytes
                    // are scanned too, which keeps anything placed after the deflate end (inside the declared size) visible.
                    out += sep + shown + sep + body
                } else { out += sep + body }
            } else {
                let shown: [UInt8] = recurse ? [UInt8](auditableBytes(of: Data(body), inflateCap: inflateCap, depth: depth + 1)) : body
                out += sep + shown
            }
            pos = en.data.upperBound
        }
        return out + sep + b[pos...]
    }

    // MARK: KTX

    private static func u32(_ b: [UInt8], _ at: Int, _ little: Bool) -> Int? {
        guard at >= 0, at + 4 <= b.count else { return nil }
        let x = Array(b[at..<(at + 4)])
        return little ? Int(x[3]) << 24 | Int(x[2]) << 16 | Int(x[1]) << 8 | Int(x[0])
                      : Int(x[0]) << 24 | Int(x[1]) << 16 | Int(x[2]) << 8 | Int(x[3])
    }

    /// Little-endian u64, nil if it does not fit a non-negative Int.
    private static func u64le(_ b: [UInt8], _ at: Int) -> Int? {
        guard at >= 0, at + 8 <= b.count else { return nil }
        var v: UInt64 = 0
        for k in (0..<8).reversed() { v = v << 8 | UInt64(b[at + k]) }
        return v <= UInt64(Int32.max) * 4 ? Int(v) : nil
    }

    /// Everything outside `payload` (byte ranges, which must be inside the file and not overlap).
    /// Any invalid range means the whole file is returned.
    private static func excluding(_ b: [UInt8], _ payload: [Range<Int>]) -> [UInt8] {
        var out: [UInt8] = []
        var pos = 0
        for r in payload.sorted(by: { $0.lowerBound < $1.lowerBound }) {
            guard r.lowerBound >= pos, r.upperBound <= b.count else { return b }
            out += sep + b[pos..<r.lowerBound]
            pos = r.upperBound
        }
        return out + sep + b[pos...]
    }

    /// KTX 1: all bytes except each mip level's image data (the u32 sizes, padding, key/value data and trailing bytes are scanned).
    static func ktx1(_ b: [UInt8]) -> [UInt8] {
        guard b.count >= 64, let mark = u32(b, 12, true), mark == 0x04030201 || mark == 0x01020304 else { return b }
        let little = mark == 0x04030201
        guard let arrays = u32(b, 48, little), let faces = u32(b, 52, little),
              let levels = u32(b, 56, little), let kv = u32(b, 60, little), levels <= 32 else { return b }
        var payload: [Range<Int>] = []
        var pos = 64 + kv
        let perFace = faces > 1 && arrays == 0                   // plain cube map: imageSize is per face
        for _ in 0..<max(levels, 1) {
            guard let size = u32(b, pos, little) else { return b }
            pos += 4
            for _ in 0..<(perFace ? faces : 1) {
                guard size <= b.count, pos + size <= b.count else { return b }
                payload.append(pos..<(pos + size))
                pos += size
                pos += (4 - size % 4) % 4                        // padding is scanned: it lies outside the range
            }
        }
        return excluding(b, payload)
    }

    /// KTX 2: all bytes except the level images listed in the level index (DFD, key/value data, supercompression
    /// global data, padding and trailing bytes are scanned).
    static func ktx2(_ b: [UInt8]) -> [UInt8] {
        guard b.count >= 80, let levels = u32(b, 40, true), levels <= 32 else { return b }
        var payload: [Range<Int>] = []
        for k in 0..<max(levels, 1) {
            guard let off = u64le(b, 80 + 24 * k), let len = u64le(b, 88 + 24 * k),
                  off >= 80 + 24 * max(levels, 1), off + len <= b.count else { return b }   // out of range: scan whole file
            payload.append(off..<(off + len))
        }
        return excluding(b, payload)
    }

    // MARK: Radiance HDR

    /// Header lines, resolution line and every byte after the last RLE scanline. The scanlines are skipped.
    /// No blank line within 64 KiB, a bad resolution line, a scanline that is not new-style RLE, or any run that
    /// does not add up: everything from there on is scanned raw. Nothing is allocated from a length field.
    static func radiance(_ b: [UInt8]) -> [UInt8] {
        let limit = min(b.count, 64 * 1024)
        var blank: Int?                                           // index just after the first "\n\n"
        var k = 1
        while k < limit { if b[k] == 0x0A, b[k - 1] == 0x0A { blank = k + 1; break }; k += 1 }
        guard let resStart = blank, let nl = b[resStart...].prefix(64).firstIndex(of: 0x0A) else { return b }
        let line = String(decoding: b[resStart..<nl], as: UTF8.self).split(separator: " ", omittingEmptySubsequences: false)
        guard line.count == 4, ["-Y", "+Y", "-X", "+X"].contains(String(line[0])),
              line[1].allSatisfy(\.isASCII), line[3].allSatisfy(\.isASCII),
              let h = Int(line[1]), let w = Int(line[3]), (1...32768).contains(h), (1...32768).contains(w),
              ["-X", "+X", "-Y", "+Y"].contains(String(line[2])) else { return b }
        var payload: [Range<Int>] = []
        var i = nl + 1
        scanlines: for _ in 0..<h {
            let start = i
            guard w >= 8, w <= 32767, i + 4 <= b.count, b[i] == 2, b[i + 1] == 2, b[i + 2] & 0x80 == 0,
                  Int(b[i + 2]) << 8 | Int(b[i + 3]) == w else { break }      // flat or old-style: scan the rest raw
            i += 4
            for _ in 0..<4 {
                var got = 0
                while got < w {
                    guard i < b.count else { break scanlines }
                    let n = Int(b[i]); i += 1
                    if n > 128 {
                        guard got + (n - 128) <= w, i < b.count else { i = start; break scanlines }
                        got += n - 128; i += 1
                    } else {
                        guard n > 0, got + n <= w, i + n <= b.count else { i = start; break scanlines }
                        got += n; i += n
                    }
                }
            }
            payload.append(start..<i)
        }
        return excluding(b, payload)
    }
}
