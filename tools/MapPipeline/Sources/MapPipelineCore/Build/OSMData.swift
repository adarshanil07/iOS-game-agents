// Owner: map-data task (gameplay-engineer). Reads the cached Overpass answer. Raw tags exist only inside
// this struct; everything the builder keeps goes through `TagFilter` first (docs/SECURITY.md rules 10-11b).
import Foundation

public struct OSMData: Sendable {
    public struct Way: Sendable {
        public var id: Int64
        public var nodes: [Int64]
        public var coords: [GeoPointLite]
        public var rawTags: [String: String]
    }
    public struct Node: Sendable {
        public var id: Int64
        public var lat: Double
        public var lon: Double
        public var rawTags: [String: String]
    }
    public struct GeoPointLite: Sendable { public var lat: Double; public var lon: Double }

    public var extractDate: String
    public var ways: [Way]     // sorted by id
    public var nodes: [Node]   // point features only, sorted by id

    private struct Response: Decodable {
        struct Meta: Decodable { var timestamp_osm_base: String? }
        struct Element: Decodable {
            struct LL: Decodable { var lat: Double; var lon: Double }
            var type: String
            var id: Int64
            var lat: Double?
            var lon: Double?
            var tags: [String: String]?
            var nodes: [Int64]?
            var geometry: [LL]?
        }
        var osm3s: Meta?
        var elements: [Element]
    }

    public init(json: Data) throws {
        let r = try JSONDecoder().decode(Response.self, from: json)
        guard let stamp = r.osm3s?.timestamp_osm_base, stamp.count >= 10 else {
            throw PipelineError.missing("osm3s.timestamp_osm_base in the cache (cannot date the extract)")
        }
        extractDate = String(stamp.prefix(10))
        var w: [Way] = []
        var n: [Node] = []
        for e in r.elements {
            switch e.type {
            case "way":
                guard let ids = e.nodes, let g = e.geometry, ids.count == g.count, ids.count >= 2 else { continue }
                w.append(Way(id: e.id, nodes: ids, coords: g.map { GeoPointLite(lat: $0.lat, lon: $0.lon) }, rawTags: e.tags ?? [:]))
            case "node":
                guard let lat = e.lat, let lon = e.lon else { continue }
                n.append(Node(id: e.id, lat: lat, lon: lon, rawTags: e.tags ?? [:]))
            default: continue
            }
        }
        ways = w.sorted { $0.id < $1.id }
        nodes = n.sorted { $0.id < $1.id }
        guard !ways.isEmpty else { throw PipelineError.missing("no ways in the OSM cache") }
    }
}
