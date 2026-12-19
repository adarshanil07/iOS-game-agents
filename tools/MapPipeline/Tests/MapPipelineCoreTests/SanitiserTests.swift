// Owner: qa-engineer (starter tests written by technical-architect in T-003).
import CoreContracts
import Foundation
import Testing
@testable import MapPipelineCore

@Suite struct SanitiserTests {
    @Test func shopKeepsCategoryOnly() {
        let tags = ["shop": "supermarket", "name": "Real Shop", "brand": "Real Brand", "brand:wikidata": "Q1",
                    "operator": "Real Ltd", "website": "https://example.com", "building": "retail", "phone": "0"]
        #expect(TagFilter.filter(tags, kind: .building) == ["shop": "supermarket", "building": "retail"])
    }

    @Test func amenityNameDropped() {
        let tags = ["amenity": "fuel", "name": "Real Fuel", "operator": "Real Oil"]
        #expect(TagFilter.filter(tags, kind: .building) == ["amenity": "fuel"])
    }

    @Test func roadKeepsRefAndStreetName() {
        let tags = ["highway": "trunk", "ref": "A406", "name": "North Circular Road", "lanes": "3", "operator": "TfL"]
        #expect(TagFilter.filter(tags, kind: .highway) == ["highway": "trunk", "ref": "A406",
                                                          "name": "North Circular Road", "lanes": "3"])
    }

    @Test func serviceRoadNameDropped() {
        let tags = ["highway": "service", "name": "Superstore Access Road", "service": "parking_aisle"]
        #expect(TagFilter.filter(tags, kind: .highway) == ["highway": "service"])
    }

    @Test func keysAreRedactedFromURLs() {
        let url = "https://api.tfl.gov.uk/x?app_key=abc123&foo=1"
        #expect(Redact.url(url) == "https://api.tfl.gov.uk/x?app_key=REDACTED&foo=1")
    }

    @Test func poiNodeKeepsOnlyNodeKeys() {
        let tags = ["shop": "supermarket", "amenity": "fuel", "name": "Acme", "brand": "Acme", "brand:wikidata": "Q1",
                    "highway": "traffic_signals", "crossing": "traffic_signals"]
        #expect(TagFilter.classify(tags, element: .node) == .node)
        #expect(TagFilter.filter(tags, kind: .node) == ["highway": "traffic_signals", "crossing": "traffic_signals"])
    }

    @Test func poisAreNeverHighways() {
        for key in TagFilter.poiKeys {
            let tags = [key: "yes", "highway": "primary", "name": "Acme"]
            #expect(TagFilter.classify(tags, element: .way) == .area, "\(key)")
            #expect(TagFilter.classify(tags.merging(["building": "retail"]) { a, _ in a }, element: .way) == .building)
            #expect(TagFilter.classify(tags, element: .relation) == .area)
            #expect(TagFilter.filter(tags, kind: .highway)["name"] == nil, "\(key)")
        }
        #expect(TagFilter.classify(["highway": "trunk"], element: .way) == .highway)
        #expect(TagFilter.classify(["type": "restriction", "restriction": "no_u_turn"], element: .relation) == .relation)
        #expect(TagFilter.classify(["natural": "tree_row"], element: .way) == .area)
        #expect(TagFilter.classify(["name": "Something"], element: .way) == nil)
    }

    @Test func destinationsDroppedWithoutTheList() {
        let tags = ["highway": "trunk", "destination": "Edmonton;Acme", "destination:ref": "A10"]
        #expect(TagFilter.filter(tags, kind: .highway) == ["highway": "trunk"])
    }

    @Test func destinationsRewrittenWithTheList() throws {
        let banned = try BannedNames(names: ["Acme", "Zed Store"], spinOffs: ["acme": "Akmee"])
        let tags = ["highway": "trunk", "destination": "Edmonton;Acme;Zed Store", "destination:ref": "A10",
                    "destination:lanes": "Acme|Zed Store|Edmonton"]
        #expect(TagFilter.filter(tags, kind: .highway, banned: banned) == [
            "highway": "trunk", "destination": "Edmonton;Akmee", "destination:ref": "A10",
            "destination:lanes": "Akmee||Edmonton",
        ])
        #expect(TagFilter.sanitiseDestination("Zed Store", lanes: false, banned: banned) == nil)
        #expect(TagFilter.sanitiseDestination("Zed Store|Zed Store", lanes: true, banned: banned) == nil)
    }
}

@Suite struct ProjectionTests {
    @Test func projectionRoundTrips() {
        let projection = LocalProjection(origin: GeoPoint(lat: 51.5955, lon: 0.04))
        let p = projection.project(GeoPoint(lat: 51.606, lon: -0.027))
        #expect(p.x < 0 && p.z < 0) // west and north of the origin
        let back = projection.unproject(p)
        #expect(abs(back.lat - 51.606) < 1e-9 && abs(back.lon + 0.027) < 1e-9)
    }
}

@Suite struct NameAuditTests {
    let banned = try? BannedNames(names: ["Acme", "A&Z", "Zed Store"])

    func scratch() throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appending(path: "audit-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    @Test func findsWholeWordsCaseInsensitively() throws {
        let banned = try #require(banned)
        #expect(banned.matches(in: #"{"category":"supermarket","x":"ACME"}"#) == ["Acme"])
        #expect(banned.matches(in: "Acmeville and Macme") == [])          // inside a longer word: not a hit
        #expect(banned.matches(in: "Fresh at A&Z, today") == ["A&Z"])      // punctuation in the name
        #expect(banned.matches(in: "the zed   store") == [])                // known limit: spacing variants
        #expect(banned.matches(in: "Akme") == [])                          // known limit: near-spellings
    }

    @Test func missingOrEmptyListFails() throws {
        let dir = try scratch()
        #expect(throws: AuditError.bannedListUnreadable(dir.appending(path: "none.txt").path)) {
            try BannedNames.load(path: dir.appending(path: "none.txt").path)
        }
        let empty = dir.appending(path: "empty.txt")
        try Data("# only a comment\n\n".utf8).write(to: empty)
        #expect(throws: AuditError.bannedListEmpty(empty.path)) { try BannedNames.load(path: empty.path) }
    }

    @Test func listParsesSpinOffs() throws {
        let dir = try scratch()
        let file = dir.appending(path: "banned.txt")
        try Data("# internal\nAcme => Akmee\nZed Store\n".utf8).write(to: file)
        let list = try BannedNames.load(path: file.path)
        #expect(list.names == ["Acme", "Zed Store"])
        #expect(list.spinOff(for: "ACME") == "Akmee")
        #expect(list.spinOff(for: "Zed Store") == nil)
    }

    @Test func noPathsOrMissingPathFails() throws {
        let banned = try #require(banned)
        #expect(throws: AuditError.noPaths) { try NameAudit.run(banned: banned, paths: []) }
        #expect(throws: AuditError.unreadable("/no/such/path")) { try NameAudit.run(banned: banned, paths: ["/no/such/path"]) }
        let dir = try scratch()
        #expect(throws: AuditError.nothingScanned) { try NameAudit.run(banned: banned, paths: [dir.path]) }
    }

    @Test func recursesIntoFoldersAndBundles() throws {
        let banned = try #require(banned)
        let dir = try scratch()
        let nested = dir.appending(path: "Fake.app/Contents/.hidden")
        try FileManager.default.createDirectory(at: nested, withIntermediateDirectories: true)
        try Data("clean".utf8).write(to: dir.appending(path: "a.json"))
        try Data("sign to Zed Store".utf8).write(to: nested.appending(path: "b.json"))
        let report = try NameAudit.run(banned: banned, paths: [dir.path])
        #expect(report.filesScanned == 2)
        #expect(report.hits.map(\.name) == ["Zed Store"])
        #expect(report.hits.first?.file.hasSuffix("Fake.app/Contents/.hidden/b.json") == true)
    }

    @Test func scansNonUTF8AndUTF16Files() throws {
        let banned = try #require(banned)
        let dir = try scratch()
        var binary = Data([0xFF, 0xFE, 0x00, 0xC3, 0x28])                 // invalid UTF-8 around the name
        binary.append(Data("Acme".utf8)); binary.append(contentsOf: [0x00, 0xFF])
        try binary.write(to: dir.appending(path: "blob.bin"))
        try #require("A&Z".data(using: .utf16LittleEndian)).write(to: dir.appending(path: "le.strings"))
        try #require("Zed Store".data(using: .utf16BigEndian)).write(to: dir.appending(path: "be.strings"))
        let report = try NameAudit.run(banned: banned, paths: [dir.path])
        #expect(report.filesScanned == 3)
        #expect(Set(report.hits.map(\.name)) == ["Acme", "A&Z", "Zed Store"])
    }

    @Test func cleanFilesPass() throws {
        let banned = try #require(banned)
        let dir = try scratch()
        try Data(#"{"category":"supermarket","spinOff":"so_c01"}"#.utf8).write(to: dir.appending(path: "r.json"))
        let report = try NameAudit.run(banned: banned, paths: [dir.path])
        #expect(report == NameAudit.Report(filesScanned: 1, hits: []))
    }
}
