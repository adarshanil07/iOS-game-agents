// Owner: map-data task (gameplay-engineer). Turns OSM highway ways into a drivable-way model: sanitised tags,
// projected points, travel direction, layers and node heights.
import CoreContracts
import Foundation

/// One drivable OSM way after sanitising, in travel direction (oneway=-1 ways are reversed).
struct DWay: Sendable {
    var id: Int64
    var nodes: [Int64]
    var xz: [Vec2]
    /// Tags that passed `TagFilter` (never raw tags).
    var tags: [String: String]
    var highway: String
    var oneway: Bool
    var roundabout: Bool
    var layer: Int
    var isLink: Bool { highway.hasSuffix("_link") }
    var ref: String? { tags["ref"] }
}

/// All drivable ways plus node-level lookups the builder needs.
struct RoadModel: Sendable {
    static let drivable: Set<String> = [
        "motorway", "trunk", "primary", "secondary", "tertiary", "unclassified", "residential", "living_street",
        "motorway_link", "trunk_link", "primary_link", "secondary_link", "tertiary_link",
    ]

    var ways: [Int64: DWay] = [:]
    var sortedIDs: [Int64] = []
    /// Ways touching a node (each way once), sorted.
    var nodeWays: [Int64: [Int64]] = [:]
    var nodePos: [Int64: Vec2] = [:]
    var nodeHeight: [Int64: Double] = [:]
    var wayHeights: [Int64: [Double]] = [:]

    init(osm: OSMData, projection: LocalProjection, banned: BannedNames) {
        for w in osm.ways {
            let raw = w.rawTags
            guard TagFilter.classify(raw, element: .way) == .highway, let highway = raw["highway"],
                  Self.drivable.contains(highway) else { continue }
            if let access = raw["access"], access == "no" || access == "private" { continue }
            if let mv = raw["motor_vehicle"], mv == "no" || mv == "private" { continue }
            let tags = TagFilter.filter(raw, kind: .highway, banned: banned)
            var nodes = w.nodes
            var pts = w.coords.map { Plan.xz(projection.project(GeoPoint(lat: $0.lat, lon: $0.lon))) }
            let roundabout = tags["junction"] == "roundabout"
            let ow = tags["oneway"]
            let oneway = roundabout || ow == "yes" || ow == "true" || ow == "1" || ow == "-1"
            if ow == "-1" { nodes.reverse(); pts.reverse() }
            let layer = Int(tags["layer"] ?? "0") ?? 0
            ways[w.id] = DWay(id: w.id, nodes: nodes, xz: pts, tags: tags, highway: highway, oneway: oneway,
                              roundabout: roundabout, layer: layer)
        }
        sortedIDs = ways.keys.sorted()
        for id in sortedIDs {
            guard let w = ways[id] else { continue }
            for (i, n) in w.nodes.enumerated() {
                nodePos[n] = w.xz[i]
                if nodeWays[n]?.last != id { nodeWays[n, default: []].append(id) }
            }
        }
        computeHeights()
    }

    /// Number of distinct ways at a node. 3 or more (or any other way besides the two of a plain continuation) = junction.
    func degree(_ node: Int64) -> Int { nodeWays[node]?.count ?? 0 }

    /// A way's end node always touches at least itself; a node is a junction when 3+ way-ends meet or a way passes
    /// through it while another ends there.
    func isJunction(_ node: Int64) -> Bool {
        guard let list = nodeWays[node] else { return false }
        if list.count >= 3 { return true }
        if list.count == 2 {
            // Two ways: a plain continuation if the node is an end of both; otherwise one passes through (T junction).
            return list.contains { id in
                guard let w = ways[id] else { return false }
                return w.nodes.first != node && w.nodes.last != node
            }
        }
        return false
    }

    /// Node height from OSM `layer`: all ways at the node on the same raised (or sunken) layer = that layer's
    /// height; otherwise ground. Then each way ramps to its raised vertices at a fixed grade.
    private mutating func computeHeights() {
        for (node, list) in nodeWays {
            let layers = list.compactMap { ways[$0]?.layer }
            if let lo = layers.min(), lo > 0 { nodeHeight[node] = Double(lo) * Defaults.layerHeightMetres }
            else if let hi = layers.max(), hi < 0 { nodeHeight[node] = Double(hi) * Defaults.layerHeightMetres }
        }
        // Ramp limit across the whole network, not per way: a short way between a ground node and a deck node cannot
        // reach full deck height, and the way that continues from the deck node must start at the same height (a
        // per-way limit left a 0.8 m step at the joint). Heights are magnitudes here; the sign is restored per way.
        var mag: [Int64: Double] = [:]
        for node in nodeWays.keys { mag[node] = abs(nodeHeight[node] ?? 0) }
        var changed = true
        while changed {
            changed = false
            for id in sortedIDs {
                guard let w = ways[id] else { continue }
                let seg = (1..<w.xz.count).map { dist(w.xz[$0], w.xz[$0 - 1]) }
                for i in 1..<w.nodes.count {
                    let (p, n) = (w.nodes[i - 1], w.nodes[i])
                    let limit = Defaults.maxGrade * seg[i - 1]
                    if let a = mag[p], let b = mag[n] {
                        if b > a + limit { mag[n] = a + limit; changed = true }
                        else if a > b + limit { mag[p] = b + limit; changed = true }
                    }
                }
            }
        }
        for id in sortedIDs {
            guard let w = ways[id] else { continue }
            let sign: Double = w.nodes.contains { (nodeHeight[$0] ?? 0) < 0 } ? -1 : 1
            wayHeights[id] = w.nodes.map { sign * (mag[$0] ?? 0) }
        }
    }

    func point(_ wayID: Int64, _ i: Int) -> Vec3 {
        guard let w = ways[wayID], let h = wayHeights[wayID] else { return .zero }
        return Vec3(w.xz[i].x, h[i], w.xz[i].y)
    }
}

/// Lane, limit and class rules from sanitised tags.
enum RoadRules {
    static func roadClass(_ w: DWay) -> RoadClass {
        if w.isLink { return .slip }
        switch w.highway {
        case "motorway": return .motorway
        case "trunk": return .trunk
        case "primary": return .primary
        case "secondary": return .secondary
        case "tertiary": return .tertiary
        default: return .residential
        }
    }

    static func laneCount(_ w: DWay) -> Int {
        let total = Int(w.tags["lanes"] ?? "")
        if w.oneway { return max(1, total ?? (w.highway == "trunk" || w.highway == "motorway" ? 2 : 1)) }
        if let f = Int(w.tags["lanes:forward"] ?? "") { return max(1, f) }
        return max(1, ((total ?? 2) + 1) / 2)
    }

    static func lanes(_ w: DWay, tuning: BuildTuning) -> [LaneData] {
        let n = laneCount(w)
        let width = q(w.isLink ? tuning.defaultSlipLaneWidth : tuning.defaultLaneWidth)
        let turn = (w.tags["turn:lanes"] ?? w.tags["turn:lanes:forward"]).map { $0.split(separator: "|", omittingEmptySubsequences: false).map(String.init) } ?? []
        let bus = (w.tags["bus:lanes"] ?? w.tags["bus:lanes:forward"]).map { $0.split(separator: "|", omittingEmptySubsequences: false).map(String.init) } ?? []
        return (0..<n).map { i in
            var kind = LaneKind.general
            if bus.count == n, bus[i] == "designated" { kind = .bus }
            else if turn.count == n {
                let t = turn[i].split(separator: ";").map(String.init)
                let leftish = t.contains { $0.hasSuffix("left") }, rightish = t.contains { $0.hasSuffix("right") }
                if !t.contains("through"), t != [""], t != ["none"] {
                    if leftish && !rightish { kind = .turnLeft } else if rightish && !leftish { kind = .turnRight }
                }
            }
            return LaneData(kind: kind, widthMetres: width, busHours: nil, rightLine: i == n - 1 ? "solid" : "dashed")
        }
    }

    /// Posted limit in mph from `maxspeed` (plain numbers are km/h in OSM), else a class default.
    static func limitMph(_ w: DWay) -> (mph: Int, fromTag: Bool) {
        if let t = w.tags["maxspeed"]?.lowercased().trimmingCharacters(in: .whitespaces) {
            if t.hasSuffix("mph"), let v = Int(t.dropLast(3).trimmingCharacters(in: .whitespaces)) { return (v, true) }
            if let kmh = Double(t) { return (Int((kmh / 1.609344).rounded()), true) }
        }
        switch w.highway {
        case "motorway": return (70, false)
        case "trunk": return (50, false)
        case "primary", "secondary", "trunk_link", "primary_link": return (40, false)
        default: return (30, false)
        }
    }

    static func structure(_ w: DWay) -> RoadData.Structure {
        if let b = w.tags["bridge"], b != "no" { return .bridge }
        if let t = w.tags["tunnel"], t != "no" { return .tunnel }
        if w.layer < 0 { return .underpass }
        if w.layer > 0, !w.roundabout { return .bridge }   // raised without a bridge tag: a flyover deck
        return .ground
    }

    static func isBusRoute(_ w: DWay) -> Bool {
        w.tags.keys.contains { $0.hasPrefix("bus:lanes") || $0 == "busway" || $0.hasPrefix("busway:") }
    }
}
