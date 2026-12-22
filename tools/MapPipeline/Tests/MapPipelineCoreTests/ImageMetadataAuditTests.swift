// Owner: release-manager (T-112). The name audit reads image metadata only, never compressed pixels.
// The banned word here is a synthetic placeholder written to a temp list file; no real list is read.
import Compression
import Foundation
import Testing
@testable import MapPipelineCore

@Suite struct ImageMetadataAuditTests {
    static let word = "Zzqplaceholder"

    static func jpeg(comment: String?, pixels: [UInt8]) -> Data {
        var d: [UInt8] = [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x04, 0x4A, 0x46]              // SOI, APP0 (len 4)
        if let c = comment { let t = Array(c.utf8); d += [0xFF, 0xFE, UInt8((t.count + 2) >> 8), UInt8((t.count + 2) & 0xFF)] + t }
        d += [0xFF, 0xDA, 0x00, 0x04, 0x01, 0x02] + pixels.flatMap { $0 == 0xFF ? [0xFF, 0x00] : [$0] } + [0xFF, 0xD9]
        return Data(d)
    }

    static func chunk(_ type: String, _ body: [UInt8]) -> [UInt8] {
        let n = body.count
        return [UInt8(n >> 24 & 255), UInt8(n >> 16 & 255), UInt8(n >> 8 & 255), UInt8(n & 255)] + Array(type.utf8) + body + [0, 0, 0, 0]
    }

    static func png(text: String?, pixels: [UInt8]) -> Data {
        var d: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + chunk("IHDR", [UInt8](repeating: 0, count: 13))
        if let t = text { d += chunk("tEXt", Array("Comment".utf8) + [0] + Array(t.utf8)) }
        return Data(d + chunk("IDAT", pixels) + chunk("IEND", []))
    }

    func audit(_ data: Data, name: String) throws -> NameAudit.Report {
        let dir = FileManager.default.temporaryDirectory.appending(path: "t112-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: dir) }
        let list = dir.appending(path: "list.txt")
        try "# synthetic test list\n\(Self.word)\n".write(to: list, atomically: true, encoding: .utf8)
        let file = dir.appending(path: name)
        try data.write(to: file)
        return try NameAudit.run(banned: BannedNames.load(path: list.path), paths: [file.path])
    }

    @Test func jpegComSegmentIsCaught() throws {
        let r = try audit(Self.jpeg(comment: "made for \(Self.word) ltd", pixels: [1, 2, 3]), name: "a.jpg")
        #expect(r.hits.map(\.name) == [Self.word])
    }

    @Test func jpegIsRecognisedByContentNotExtension() throws {
        let r = try audit(Self.jpeg(comment: Self.word, pixels: [1]), name: "a.bin")
        #expect(r.hits.count == 1)
    }

    @Test func jpegPixelBytesAreNotScanned() throws {
        let pixels = Array(Self.word.utf8)                                   // the word sits in the pixel data
        let r = try audit(Self.jpeg(comment: nil, pixels: pixels), name: "a.jpg")
        #expect(r.hits.isEmpty)
    }

    @Test func randomPixelBytesAreNotScanned() throws {
        var g = SystemRandomNumberGenerator()
        let pixels = (0..<20_000).map { _ in UInt8.random(in: 0...255, using: &g) }
        #expect(try audit(Self.jpeg(comment: nil, pixels: pixels), name: "r.jpg").hits.isEmpty)
        #expect(try audit(Self.png(text: nil, pixels: pixels), name: "r.png").hits.isEmpty)
    }

    @Test func jpegTrailingDataAfterEOIIsCaught() throws {
        let d = Self.jpeg(comment: nil, pixels: [1]) + Data(Self.word.utf8)
        #expect(try audit(d, name: "t.jpg").hits.count == 1)
    }

    @Test func pngTextChunkIsCaughtAndPixelsAreNot() throws {
        #expect(try audit(Self.png(text: "by \(Self.word)", pixels: [0]), name: "a.png").hits.count == 1)
        #expect(try audit(Self.png(text: nil, pixels: Array(Self.word.utf8)), name: "b.png").hits.isEmpty)
    }

    @Test func pngTrailingDataAfterIENDIsCaught() throws {
        let d = Self.png(text: nil, pixels: [0]) + Data(Self.word.utf8)
        #expect(try audit(d, name: "t.png").hits.count == 1)
    }

    @Test func pngCompressedTextIsInflated() throws {
        let plain = Data("about \(Self.word)".utf8)
        let deflated = try (plain as NSData).compressed(using: .zlib) as Data
        let z: [UInt8] = Array("Comment".utf8) + [0, 0, 0x78, 0x9C] + deflated
        var d: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + Self.chunk("IHDR", [UInt8](repeating: 0, count: 13))
        d += Self.chunk("zTXt", z) + Self.chunk("IEND", [])
        #expect(try audit(Data(d), name: "z.png").hits.count == 1)
    }

    @Test func pngCompressedTextWithChecksumTrailerHasNoFalseHit() throws {
        let plain = Data("about nothing in particular".utf8)
        let deflated = try (plain as NSData).compressed(using: .zlib) as Data
        let z: [UInt8] = Array("Comment".utf8) + [0, 0, 0x78, 0x9C] + deflated + [0x12, 0x34, 0x56, 0x78]   // Adler-32 style trailer
        var d: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + Self.chunk("IHDR", [UInt8](repeating: 0, count: 13))
        d += Self.chunk("zTXt", z) + Self.chunk("IEND", [])
        #expect(try audit(Data(d), name: "z2.png").hits.isEmpty)
        let hit = Data("about \(Self.word)".utf8)
        let z3: [UInt8] = Array("Comment".utf8) + [0, 0, 0x78, 0x9C] + (try (hit as NSData).compressed(using: .zlib) as Data) + [0x12, 0x34, 0x56, 0x78]
        let d3: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + Self.chunk("IHDR", [UInt8](repeating: 0, count: 13)) + Self.chunk("zTXt", z3) + Self.chunk("IEND", [])
        #expect(try audit(Data(d3), name: "z3.png").hits.count == 1)
    }

    static let ktx2Id: [UInt8] = [0xAB, 0x4B, 0x54, 0x58, 0x20, 0x32, 0x30, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A]
    static let ktx1Id: [UInt8] = [0xAB, 0x4B, 0x54, 0x58, 0x20, 0x31, 0x31, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A]

    static func le32(_ v: Int) -> [UInt8] { [UInt8(v & 255), UInt8(v >> 8 & 255), UInt8(v >> 16 & 255), UInt8(v >> 24 & 255)] }

    /// One-level KTX 2: header, level index, then `dfd`, key/value data, the level payload, then `trailer`.
    static func ktx2(dfd: [UInt8] = [], kv: [UInt8], payload: [UInt8], trailer: [UInt8] = [], levelOffset: Int? = nil) -> Data {
        var h = [UInt8](repeating: 0, count: 104)
        h.replaceSubrange(0..<12, with: ktx2Id)
        let dfdOff = 104, kvOff = dfdOff + dfd.count, payOff = kvOff + kv.count
        h.replaceSubrange(40..<44, with: le32(1))               // levelCount
        h.replaceSubrange(48..<52, with: le32(dfdOff)); h.replaceSubrange(52..<56, with: le32(dfd.count))
        h.replaceSubrange(56..<60, with: le32(kvOff)); h.replaceSubrange(60..<64, with: le32(kv.count))
        h.replaceSubrange(80..<84, with: le32(levelOffset ?? payOff))   // level 0 byteOffset
        h.replaceSubrange(88..<92, with: le32(payload.count))           // byteLength
        return Data(h + dfd + kv + payload + trailer)
    }

    @Test func ktx2EverythingButPayloadIsScanned() throws {
        let w = Array(Self.word.utf8)
        #expect(try audit(Self.ktx2(kv: w, payload: [1]), name: "a.ktx2").hits.count == 1)
        #expect(try audit(Self.ktx2(dfd: w, kv: [1], payload: [1]), name: "b.ktx2").hits.count == 1)
        #expect(try audit(Self.ktx2(kv: [1], payload: [1], trailer: w), name: "c.ktx2").hits.count == 1)
        #expect(try audit(Self.ktx2(kv: [1, 2], payload: w), name: "d.ktx2").hits.isEmpty)
    }

    @Test func ktx2OffsetOutOfRangeFallsBackToRawScan() throws {
        let d = Self.ktx2(kv: [1], payload: Array(Self.word.utf8), levelOffset: 0x7FFF_FFF0)
        #expect(try audit(d, name: "h.ktx2").hits.count == 1)
    }

    @Test func ktx1EverythingButLevelDataIsScanned() throws {
        func ktx1(kv: [UInt8], payload: [UInt8], trailer: [UInt8] = []) -> Data {
            var h = [UInt8](repeating: 0, count: 64)
            h.replaceSubrange(0..<12, with: Self.ktx1Id)
            h.replaceSubrange(12..<16, with: Self.le32(0x04030201))
            h.replaceSubrange(56..<60, with: Self.le32(1)); h.replaceSubrange(60..<64, with: Self.le32(kv.count))
            return Data(h + kv + Self.le32(payload.count) + payload + trailer)
        }
        let w = Array(Self.word.utf8)
        #expect(try audit(ktx1(kv: w, payload: [1, 2, 3, 4]), name: "a.ktx").hits.count == 1)
        #expect(try audit(ktx1(kv: [1, 2], payload: [1, 2, 3, 4], trailer: w), name: "b.ktx").hits.count == 1)
        #expect(try audit(ktx1(kv: [1, 2], payload: w), name: "c.ktx").hits.isEmpty)
    }

    @Test func pngFakeIDATAfterIENDIsCaughtAndStopsAtFirstIEND() throws {
        let d = Self.png(text: nil, pixels: [0]) + Data(Self.chunk("IDAT", [0x20] + Array(Self.word.utf8) + [0x20])) + Data(Self.chunk("IEND", []))
        #expect(try audit(d, name: "f.png").hits.count == 1)
    }

    @Test func jpegNonCommentSegmentsAreScanned() throws {
        var d: [UInt8] = [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x04, 0x4A, 0x46]
        let t = Array(Self.word.utf8)
        d += [0xFF, 0xDB, UInt8((t.count + 2) >> 8), UInt8((t.count + 2) & 255)] + t          // DQT
        d += [0xFF, 0xDA, 0x00, 0x04, 0x01, 0x02, 1, 2, 3, 0xFF, 0xD9]
        #expect(try audit(Data(d), name: "q.jpg").hits.count == 1)
    }

    @Test func jpegEntropyDataWithoutEOIIsScannedRaw() throws {
        let d: [UInt8] = [0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x04, 0x4A, 0x46, 0xFF, 0xDA, 0x00, 0x04, 0x01, 0x02] + Array(Self.word.utf8)
        #expect(try audit(Data(d), name: "n.jpg").hits.count == 1)
    }

    @Test func jpegSegmentLengthPastEOFFallsBackToRawScan() throws {
        let d: [UInt8] = [0xFF, 0xD8, 0xFF, 0xDB, 0xFF, 0xF0] + Array(Self.word.utf8)
        #expect(try audit(Data(d), name: "l.jpg").hits.count == 1)
    }

    @Test func pngChunkLengthFFFFFFFFFallsBackToRawScan() throws {
        var d: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, 0xFF, 0xFF, 0xFF, 0xFF] + Array("tEXt".utf8)
        d += [0x20] + Array(Self.word.utf8)
        #expect(try audit(Data(d), name: "l.png").hits.count == 1)
    }

    @Test func zlibBombIsCappedAndRawBytesAreScanned() throws {
        let bomb = try (Data(count: 1 << 20) as NSData).compressed(using: .zlib) as Data   // about 1 KB, inflates to 1 MB
        #expect(bomb.count < 4096)
        var d: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A] + Self.chunk("IHDR", [UInt8](repeating: 0, count: 13))
        d += Self.chunk("zTXt", Array("Comment".utf8) + [0, 0, 0x78, 0x9C] + bomb + Array(Self.word.utf8)) + Self.chunk("IEND", [])
        let out = ImageMetadata.auditableBytes(of: Data(d), inflateCap: 64 * 1024)
        #expect(out.count < 16 * 1024)                           // the 1 MB of zeros was never kept
        #expect(!NameAudit.scan(data: out, file: "b.png", banned: try BannedNames(names: [Self.word])).isEmpty)
    }

    @Test func utf16AtOddOffsetIsCaught() throws {
        let units = Array(Self.word.utf16).flatMap { [UInt8($0 & 255), UInt8($0 >> 8)] }
        let d = Data([0x41] + units)
        #expect(try audit(d, name: "o.bin").hits.count == 1)
    }

    // MARK: Radiance HDR (T-137)

    /// Width 16, one scanline: channel 0 is a literal run of `r`, channels 1 to 3 are a run of 16 zeros.
    static func hdr(header: String = "FORMAT=32-bit_rle_rgbe\n", res: String = "-Y 1 +X 16", literal: [UInt8], trailer: [UInt8] = []) -> Data {
        var d = Array("#?RADIANCE\n\(header)\n\(res)\n".utf8)
        d += [2, 2, 0, 16, 16] + literal + Array([[UInt8]](repeating: [0x90, 0], count: 3).joined())
        return Data(d + trailer)
    }
    static var spaced: [UInt8] { [0x20] + Array(word.utf8) + [0x20] }   // 16 bytes, non-letter neighbours

    @Test func radianceHeaderCommentIsCaught() throws {
        let d = Self.hdr(header: "# made by \(Self.word)\nFORMAT=32-bit_rle_rgbe\n", literal: [UInt8](repeating: 1, count: 16))
        #expect(try audit(d, name: "a.hdr").hits.count == 1)
    }

    @Test func radiancePixelBytesAreNotScanned() throws {
        let d = Self.hdr(literal: Self.spaced)
        #expect(try audit(d, name: "a.hdr").hits.isEmpty)
        #expect(try audit(d, name: "a.txt-not-radiance").hits.isEmpty)
        let raw = NameAudit.scan(data: d, file: "a", banned: try BannedNames(names: [Self.word]))
        #expect(raw.count == 1)                                  // the same bytes scanned raw do hit
    }

    @Test func radianceTrailingDataAfterLastScanlineIsCaught() throws {
        let d = Self.hdr(literal: [UInt8](repeating: 1, count: 16), trailer: [0x20] + Array(Self.word.utf8))
        #expect(try audit(d, name: "t.hdr").hits.count == 1)
    }

    @Test func radianceIsRecognisedByContentNotExtension() throws {
        #expect(try audit(Self.hdr(header: "# \(Self.word)\n", literal: [UInt8](repeating: 1, count: 16)), name: "a.bin").hits.count == 1)
        #expect(try audit(Self.hdr(literal: Self.spaced), name: "a.bin").hits.isEmpty)
    }

    @Test func radianceBadRunLengthFallsBackToRawScan() throws {
        var d = Array("#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 1 +X 16\n".utf8)
        d += [2, 2, 0, 16, 100] + Self.spaced                    // literal count 100 overshoots the width
        #expect(try audit(Data(d), name: "b.hdr").hits.count == 1)
    }

    @Test func radianceMissingBlankLineOrBadResolutionScansWholeFile() throws {
        let noBlank = Array("#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n".utf8) + Self.spaced
        #expect(try audit(Data(noBlank), name: "c.hdr").hits.count == 1)
        #expect(try audit(Self.hdr(res: "-Y 99999 +X 16", literal: Self.spaced), name: "d.hdr").hits.count == 1)
        #expect(try audit(Self.hdr(res: "garbage", literal: Self.spaced), name: "e.hdr").hits.count == 1)
    }

    @Test func radianceOldStyleScanlineScansRestRaw() throws {
        var d = Array("#?RADIANCE\nFORMAT=32-bit_rle_rgbe\n\n-Y 1 +X 16\n".utf8)
        d += [1, 1, 1, 1] + Self.spaced
        #expect(try audit(Data(d), name: "o.hdr").hits.count == 1)
    }
}

// T-137b: USDZ (stored zip) walking.
extension ImageMetadataAuditTests {
    static func zle32(_ v: Int) -> [UInt8] { (0..<4).map { UInt8(v >> (8 * $0) & 255) } }
    static func zle16(_ v: Int) -> [UInt8] { (0..<2).map { UInt8(v >> (8 * $0) & 255) } }

    /// Minimal stored zip.
    static func zip(_ files: [(String, Data)]) -> [UInt8] {
        var out: [UInt8] = [], cd: [UInt8] = []
        for (name, data) in files {
            let n = Array(name.utf8), d = [UInt8](data)
            cd += [0x50, 0x4B, 0x01, 0x02] + zle16(20) + zle16(20) + zle16(0) + zle16(0) + zle16(0) + zle16(0) + zle32(0)
                + zle32(d.count) + zle32(d.count) + zle16(n.count) + zle16(0) + zle16(0) + zle16(0) + zle16(0) + zle32(0) + zle32(out.count) + n
            out += [0x50, 0x4B, 0x03, 0x04] + zle16(20) + zle16(0) + zle16(0) + zle16(0) + zle16(0) + zle32(0)
                + zle32(d.count) + zle32(d.count) + zle16(n.count) + zle16(0) + n + d
        }
        let cdOff = out.count
        return out + cd + [0x50, 0x4B, 0x05, 0x06] + zle16(0) + zle16(0) + zle16(files.count) + zle16(files.count)
            + zle32(cd.count) + zle32(cdOff) + zle16(0)
    }

    @Test func zipJpegPixelsAreNotScanned() throws {
        let z = Self.zip([("a.usda", Data("#usda 1.0".utf8)), ("t.jpg", Self.jpeg(comment: nil, pixels: Array(Self.word.utf8)))])
        #expect(try audit(Data(z), name: "m.usdz").hits.isEmpty)
    }

    @Test func zipJpegCommentIsCaught() throws {
        let z = Self.zip([("t.jpg", Self.jpeg(comment: Self.word, pixels: [1]))])
        #expect(try audit(Data(z), name: "m.usdz").hits.count == 1)
    }

    @Test func zipUsdaTextIsCaught() throws {
        let z = Self.zip([("a.usda", Data("#usda 1.0\n(customLayerData = {string note = \"\(Self.word)\"})".utf8))])
        #expect(try audit(Data(z), name: "m.usdz").hits.map(\.name) == [Self.word])
    }

    @Test func zipEntryNameIsCaught() throws {
        let z = Self.zip([("\(Self.word).bin", Data([1, 2, 3]))])
        #expect(try audit(Data(z), name: "m.usdz").hits.count == 1)
    }

    /// Zip builder with deflated entries and an EOCD comment. Deflated entries use real compression.
    static func zipX(_ files: [(String, Data, Bool)], comment: [UInt8] = [], afterDeflate: [UInt8] = []) -> [UInt8] {
        var out: [UInt8] = [], cd: [UInt8] = []
        for (name, data, deflate) in files {
            let n = Array(name.utf8), u = [UInt8](data)
            let d = deflate ? compress(u) + afterDeflate : u
            let m = deflate ? 8 : 0
            cd += [0x50, 0x4B, 0x01, 0x02] + zle16(20) + zle16(20) + zle16(0) + zle16(m) + zle16(0) + zle16(0) + zle32(0)
                + zle32(d.count) + zle32(u.count) + zle16(n.count) + zle16(0) + zle16(0) + zle16(0) + zle16(0) + zle32(0) + zle32(out.count) + n
            out += [0x50, 0x4B, 0x03, 0x04] + zle16(20) + zle16(0) + zle16(m) + zle16(0) + zle16(0) + zle32(0)
                + zle32(d.count) + zle32(u.count) + zle16(n.count) + zle16(0) + n + d
        }
        let cdOff = out.count
        return out + cd + [0x50, 0x4B, 0x05, 0x06] + zle16(0) + zle16(0) + zle16(files.count) + zle16(files.count)
            + zle32(cd.count) + zle32(cdOff) + zle16(comment.count) + comment
    }

    static func compress(_ u: [UInt8]) -> [UInt8] {
        let cap = u.count + 1024
        let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: cap)
        defer { dst.deallocate() }
        let n = compression_encode_buffer(dst, cap, u, u.count, nil, COMPRESSION_ZLIB)
        return Array(UnsafeBufferPointer(start: dst, count: n))
    }

    static func contains(_ b: [UInt8], _ w: String) -> Bool {
        let n = Array(w.utf8)
        return b.count >= n.count && (0...(b.count - n.count)).contains { b[$0..<($0 + n.count)].elementsEqual(n) }
    }

    /// A stored JPEG whose scan data holds the word: only a raw scan can see it.
    static var pixelWord: Data { jpeg(comment: nil, pixels: Array(word.utf8)) }
    static var pixelZip: [UInt8] { zip([("t.jpg", pixelWord)]) }
    static func cdStart(_ z: [UInt8]) -> Int { let e = z.count - 22; return Int(z[e + 16]) | Int(z[e + 17]) << 8 | Int(z[e + 18]) << 16 | Int(z[e + 19]) << 24 }

    @Test func validZipWithWordOnlyInPixelsHasNoHits() throws {
        #expect(try audit(Data(Self.pixelZip), name: "v.usdz").hits.isEmpty)
    }

    @Test func hostileEocdOffsetsFallBackToRaw() throws {
        for off in [0xFFFF_FFFF, 0x7FFF_FFFF, Self.pixelZip.count, 3] {
            var z = Self.pixelZip
            let e = z.count - 22
            z.replaceSubrange((e + 16)..<(e + 20), with: Self.zle32(off))
            #expect(try audit(Data(z), name: "h.usdz").hits.count == 1)
        }
        var z = Self.pixelZip                                                // entry count far beyond the file
        let e = z.count - 22
        z.replaceSubrange((e + 10)..<(e + 12), with: [0xFE, 0xFF])
        #expect(try audit(Data(z), name: "h2.usdz").hits.count == 1)
    }

    @Test func hostileCentralDirectoryOffsetFallsBackToRaw() throws {
        for off in [0x4000_0000, 0xFFFF_FFFF, 2] {
            var y = Self.pixelZip
            let cd = Self.cdStart(y)
            y.replaceSubrange((cd + 42)..<(cd + 46), with: Self.zle32(off))
            #expect(try audit(Data(y), name: "h3.usdz").hits.count == 1)
        }
    }

    @Test func truncatedZipIsScannedRaw() throws {
        let z = Self.pixelZip
        for cut in [10, 40, z.count / 2, z.count - 30, z.count - 1] {
            _ = try audit(Data(z.prefix(cut)), name: "t\(cut).usdz")          // must not crash
        }
        #expect(try audit(Data(z.prefix(z.count - 30)), name: "t.usdz").hits.count == 1)
        #expect(try audit(Data(z.prefix(z.count - 1)), name: "t2.usdz").hits.count == 1)
    }

    @Test func deflatedEntryIsInflatedAndCaught() throws {
        let text = Data("#usda 1.0\n(note = \"\(Self.word)\")\n".utf8)
        let z = Self.zipX([("a.usda", text, true)])
        #expect(!Self.contains(z, Self.word))                                // really compressed
        #expect(try audit(Data(z), name: "d.usdz").hits.count == 1)
        let clean = Self.zipX([("a.usda", Data("#usda 1.0\n".utf8), true)])
        #expect(try audit(Data(clean), name: "d2.usdz").hits.isEmpty)
    }

    @Test func deflatedEntryTrailingBytesAfterStreamEndAreCaught() throws {
        let body = Data("#usda 1.0\n".utf8)
        let z = Self.zipX([("a.usda", body, true)], afterDeflate: Array("..\(Self.word)..".utf8))
        #expect(!Self.contains(z, "#usda"))
        #expect(try audit(Data(z), name: "t.usdz").hits.count == 1)
        let clean = Self.zipX([("a.usda", body, true)], afterDeflate: [1, 2, 3, 4])
        #expect(try audit(Data(clean), name: "t2.usdz").hits.isEmpty)
    }

    @Test func overlappingEntriesFallBackToRaw() throws {
        let one = Self.jpeg(comment: nil, pixels: Array(Self.word.utf8))
        var z = Self.zip([("a.jpg", one), ("b.jpg", one)])
        #expect(try audit(Data(z), name: "ok.usdz").hits.isEmpty)
        let second = Self.cdStart(z) + 46 + 5
        z.replaceSubrange((second + 42)..<(second + 46), with: Self.zle32(0))   // both entries now share one data range
        #expect(try audit(Data(z), name: "ov.usdz").hits.count == 1)
    }

    @Test func zip64MarkersFallBackToRaw() throws {
        for field in [20, 24, 42] {                                          // compressed size, size, local header offset
            var z = Self.pixelZip
            let cd = Self.cdStart(z)
            z.replaceSubrange((cd + field)..<(cd + field + 4), with: Self.zle32(0xFFFF_FFFF))
            #expect(try audit(Data(z), name: "z\(field).usdz").hits.count == 1)
        }
        var a = Self.pixelZip
        a.replaceSubrange((a.count - 12)..<(a.count - 8), with: Self.zle32(0xFFFF_FFFF))   // EOCD directory size
        #expect(try audit(Data(a), name: "z64a.usdz").hits.count == 1)
        var c = Self.pixelZip
        c.replaceSubrange((c.count - 12)..<(c.count - 10), with: [0xFF, 0xFF])             // EOCD total entries
        #expect(try audit(Data(c), name: "z64c.usdz").hits.count == 1)
    }

    @Test func eocdCommentIsScanned() throws {
        let clean = Self.zip([("t.jpg", Self.pixelWord)])
        var withComment = clean
        withComment.replaceSubrange((withComment.count - 2)..<withComment.count, with: Self.zle16(6))
        withComment += Array("note.. ".utf8.prefix(6))
        #expect(try audit(Data(withComment), name: "c0.usdz").hits.isEmpty)   // walked, pixels still skipped
        let hit = Self.zipX([("t.jpg", Self.pixelWord, false)], comment: Array("x \(Self.word) y".utf8))
        #expect(try audit(Data(hit), name: "c1.usdz").hits.count == 1)
    }

    @Test func zipInsideZipIsWalked() throws {
        let inner = Self.pixelZip
        #expect(try audit(Data(Self.zip([("in.usdz", Data(inner))])), name: "n0.usdz").hits.isEmpty)   // walked: pixels skipped
        let innerHit = Self.zip([("a.usda", Data(" \(Self.word) ".utf8))])
        #expect(try audit(Data(Self.zip([("in.usdz", Data(innerHit))])), name: "n1.usdz").hits.count == 1)
    }

    @Test func zipNestedDeeperThanCapIsStillScanned() throws {
        let deep = Self.zip([("a.usda", Data(" \(Self.word) ".utf8))])
        var z = deep
        for _ in 0..<5 { z = Self.zip([("n.usdz", Data(z))]) }
        #expect(try audit(Data(z), name: "deep.usdz").hits.count == 1)
        var clean = Self.zip([("a.usda", Data("#usda".utf8))])
        for _ in 0..<5 { clean = Self.zip([("n.usdz", Data(clean))]) }
        #expect(try audit(Data(clean), name: "deepc.usdz").hits.isEmpty)
    }

    @Test func deflatedEntryAtTheDepthCapIsInflatedAndScanned() throws {
        let text = Data("#usda 1.0\n(note = \"\(Self.word)\")\n".utf8)
        let capped = Self.zipX([("a.usda", text, true)])
        #expect(!Self.contains(capped, Self.word))
        let z = Self.zip([("l1.usdz", Data(Self.zip([("l2.usdz", Data(capped))])))])   // capped zip is at depth 2
        #expect(try audit(Data(z), name: "cap.usdz").hits.count == 1)
    }
}
