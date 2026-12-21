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

    @Test func ktx2KeyValueDataIsCaughtAndPayloadIsNot() throws {
        func ktx2(kv: [UInt8], payload: [UInt8]) -> Data {
            var h = [UInt8](repeating: 0, count: 80)
            h.replaceSubrange(0..<12, with: [0xAB, 0x4B, 0x54, 0x58, 0x20, 0x32, 0x30, 0xBB, 0x0D, 0x0A, 0x1A, 0x0A])
            h[56] = 80                                          // kvdByteOffset (little endian u32)
            h[60] = UInt8(kv.count)                             // kvdByteLength
            return Data(h + kv + payload)
        }
        #expect(try audit(ktx2(kv: Array(Self.word.utf8), payload: [1]), name: "a.ktx2").hits.count == 1)
        #expect(try audit(ktx2(kv: [1, 2], payload: Array(Self.word.utf8)), name: "b.ktx2").hits.isEmpty)
    }
}
