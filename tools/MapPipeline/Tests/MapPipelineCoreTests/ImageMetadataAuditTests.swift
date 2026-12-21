// Owner: release-manager (T-112). The name audit reads image metadata only, never compressed pixels.
// The banned word here is a synthetic placeholder written to a temp list file; no real list is read.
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
}
