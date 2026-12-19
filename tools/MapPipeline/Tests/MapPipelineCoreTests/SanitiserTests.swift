// Owner: qa-engineer (starter tests written by technical-architect in T-003).
import CoreContracts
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

    @Test func auditFindsBannedWholeWords() {
        let hits = NameAudit.scan(text: #"{"category":"supermarket","x":"Acme"}"#, file: "f", banned: ["acme", "Zed"])
        #expect(hits.map(\.name) == ["acme"])
    }

    @Test func projectionRoundTrips() {
        let projection = LocalProjection(origin: GeoPoint(lat: 51.5955, lon: 0.04))
        let p = projection.project(GeoPoint(lat: 51.606, lon: -0.027))
        #expect(p.x < 0 && p.z < 0) // west and north of the origin
        let back = projection.unproject(p)
        #expect(abs(back.lat - 51.606) < 1e-9 && abs(back.lon + 0.027) < 1e-9)
    }
}
