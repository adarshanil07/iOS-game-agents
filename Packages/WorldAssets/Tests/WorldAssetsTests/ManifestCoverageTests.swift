// Owner: qa-engineer (T-032, from the T-030 review): the manifest and the Resources folder agree both ways.
import Foundation
import Testing
@testable import WorldAssets

@Suite struct ManifestCoverageTests {
    /// `<package>/Sources/WorldAssets/Resources`, found from this file's path (the built bundle may flatten or rename).
    static let resourcesFolder = URL(fileURLWithPath: #filePath)
        .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()
        .appending(path: "Sources/WorldAssets/Resources")

    static func filesOnDisk() throws -> [String] {
        let names = try FileManager.default.contentsOfDirectory(atPath: resourcesFolder.path())
        return names.filter { $0 != "manifest.json" && !$0.hasPrefix(".") }.sorted()
    }

    @Test func resourcesFolderIsFound() throws {
        #expect(try Self.filesOnDisk().count > 10)
    }

    @Test func everyFileHasExactlyOneManifestEntry() throws {
        let entries = try WorldAssets.manifest().assets.map(\.file)
        for file in try Self.filesOnDisk() {
            #expect(entries.filter { $0 == file }.count == 1, "\(file) needs exactly one manifest entry")
        }
    }

    @Test func everyManifestEntryHasAFile() throws {
        let disk = Set(try Self.filesOnDisk())
        for entry in try WorldAssets.manifest().assets {
            #expect(disk.contains(entry.file), "manifest entry \(entry.file) has no file in Resources")
        }
    }

    @Test func noDuplicateEntries() throws {
        let entries = try WorldAssets.manifest().assets.map(\.file)
        #expect(Set(entries).count == entries.count)
    }
}
