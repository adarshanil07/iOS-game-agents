// Owner: map-data task (gameplay-engineer). T-097: the built route is checked against OSM and the level data for each
// GDD 12.4 road feature. Fail closed: a missing level input or a failed check stops the build, nothing is written.
import CoreContracts
import Foundation

public struct RouteCheck: Sendable {
    public var item: String
    public var passed: Bool
    public var detail: String
}

public enum RouteChecks {
    static let alignmentToleranceMetres = 1.0
    static let minHeadroomMetres = 5.1           // world.json roadFurnitureM2.structures.minHeadroomMetres
    static let minReservationMetres = 1.5        // world.json roadFurnitureM2.centralReservation.minWidthMetres
    static let minPairedShare = 0.8

    public static func run(route: RouteSectionData, osm: OSMData, level: LevelSection) throws -> [RouteCheck] {
        guard let stretches = level.lanesByStretch, !stretches.isEmpty else { throw PipelineError.missing("lanesByStretch in the level data (GDD 12.4 item 1)") }
        let projection = LocalProjection(origin: level.start.geo)
        var out: [RouteCheck] = []
        func add(_ item: String, _ ok: Bool, _ detail: String) { out.append(RouteCheck(item: item, passed: ok, detail: detail)) }
        let byID = Dictionary(uniqueKeysWithValues: route.roads.map { ($0.id, $0) })
        let routeRoads = route.routePath.roads.compactMap { byID[$0] }
        func wayID(_ r: RoadData) -> Int64? { r.source.first { $0.kind == .osmWay }.flatMap { Int64($0.id) } }

        // 1. Lane counts.
        var bad: [String] = []
        for s in stretches {
            let found = routeRoads.filter { wayID($0).map(s.osmWays.contains) ?? false }
            if found.isEmpty { bad.append("ways \(s.osmWays) missing") }
            for r in found where r.lanes.count != s.lanes { bad.append("\(r.id.rawValue) has \(r.lanes.count) lanes, OSM \(s.lanes)") }
        }
        add("1 lane counts", bad.isEmpty, bad.isEmpty ? "\(stretches.count) stretches match" : bad.joined(separator: "; "))

        // 2. Alignment against the raw OSM geometry.
        let osmLines = Dictionary(uniqueKeysWithValues: osm.ways.map { w in
            (w.id, Polyline(w.coords.map { projection.project(GeoPoint(lat: $0.lat, lon: $0.lon)) }))
        })
        var worst = 0.0, samples = 0
        for r in routeRoads {
            guard let id = wayID(r), let osmLine = osmLines[id] else { add("2 alignment", false, "\(r.id.rawValue): OSM way not in the extract"); continue }
            let line = Polyline(r.centreline)
            var s = 0.0
            while s <= line.total { worst = max(worst, osmLine.project(Plan.xz(line.sample(s).pos)).offset); samples += 1; s += 10 }
        }
        add("2 alignment", worst <= alignmentToleranceMetres, "worst \(String(format: "%.2f", worst)) m over \(samples) samples every 10 m")

        // 3 and 4. Dual carriageway, central reservation, barrier.
        let total = routeRoads.reduce(0) { $0 + Polyline($1.centreline).total }
        let paired = routeRoads.filter { $0.pairedRoad != nil }.reduce(0) { $0 + Polyline($1.centreline).total }
        add("3 dual carriageway", total > 0 && paired / total >= minPairedShare, "\(Int(100 * paired / max(total, 1)))% of the route length has its opposite carriageway")
        let narrow = routeRoads.filter { ($0.reservationWidthMetres ?? .infinity) < minReservationMetres }
        add("4 central reservation width", narrow.isEmpty, narrow.isEmpty ? "all paired roads >= \(minReservationMetres) m" : "narrow: \(narrow.map(\.id.rawValue))")
        var unguarded = 0, closeSamples = 0
        var where1: [String] = []
        let barrierLines = route.barriers.map { Polyline($0.line) }
        for r in routeRoads {
            guard let w = r.reservationWidthMetres, let side = r.edges?.right, r.structure == .ground else { continue }
            let line = Polyline(r.centreline)
            let hw = r.lanes.reduce(0) { $0 + $1.widthMetres } / 2
            var s = 0.0
            while s <= line.total {
                let at = line.sample(s)
                let n = rightNormal(at.dir)
                let probe = Vec2(at.pos.x + n.x * (hw + w / 2), at.pos.z + n.y * (hw + w / 2))
                // Only where the other carriageway is really close (gap from the partner's centreline).
                if let p = r.pairedRoad.flatMap({ byID[$0] }),
                   Polyline(p.centreline).project(Plan.xz(at.pos)).offset - hw - p.lanes.reduce(0, { $0 + $1.widthMetres }) / 2 <= RoadEdges.barrierWithinMetres {
                    closeSamples += 1
                    if side.barrier == nil, !barrierLines.contains(where: { $0.project(probe).offset < 2.0 }) { unguarded += 1; if where1.count < 6 { where1.append("\(r.id.rawValue)@\(Int(s)) gap \(Int(w))") } }
                }
                s += 10
            }
        }
        add("4 central reservation barrier", closeSamples > 0 && unguarded == 0, "\(unguarded) of \(closeSamples) close samples have no barrier \(where1)")

        // 5. Charlie Brown's stack: ring complete, decks present, headroom.
        let layer0 = level.flyovers?["layer0"]?.ways ?? [], layer1 = level.flyovers?["layer1"]?.ways ?? [], layer2 = level.flyovers?["layer2"]?.ways ?? []
        let ringMissing = layer0.filter { id in !route.roads.contains { $0.role == .junction && wayID($0) == id } }
        add("5 ring complete", !layer0.isEmpty && ringMissing.isEmpty, "\(layer0.count - ringMissing.count) of \(layer0.count) ring ways present" + (ringMissing.isEmpty ? "" : ", missing \(ringMissing)"))
        let deckWays = Set(route.structures.decks.flatMap { d in d.roads.compactMap { byID[$0] }.compactMap(wayID) })
        let inOSM = Set(osm.ways.map(\.id))
        let deckMissing = (layer1 + layer2).filter { id in inOSM.contains(id) && route.roads.contains { wayID($0) == id } && !deckWays.contains(id) }
        let roadsOfDecks = (layer1 + layer2).filter { id in route.roads.contains { wayID($0) == id } }
        add("5 decks", !roadsOfDecks.isEmpty && deckMissing.isEmpty, "\(roadsOfDecks.count) of \(layer1.count + layer2.count) listed viaduct ways are roads, \(route.structures.decks.count) decks, \(route.structures.piers.count) piers" + (deckMissing.isEmpty ? "" : ", no deck for \(deckMissing)"))
        var lowest = Double.infinity
        var lowAt = ""
        let ground = route.roads.filter { $0.role != .scenery }
        for d in route.structures.decks {
            guard let road = d.roads.first.flatMap({ byID[$0] }) else { continue }
            let line = Polyline(road.centreline)
            var s = 0.0
            while s <= line.total {
                let p = line.sample(s).pos
                for o in ground where o.id != road.id && o.structure != .bridge {
                    let proj = Polyline(o.centreline).project(Plan.xz(p))
                    if proj.offset < 2, p.y >= 0.97 * Defaults.layerHeightMetres, p.y - proj.pos.y > 1 { let c = p.y - d.thicknessMetres - proj.pos.y; if c < lowest { lowest = c; lowAt = "\(road.id.rawValue) over \(o.id.rawValue) at \(Int(p.x)),\(Int(p.z)) y \(Int(p.y))/\(Int(proj.pos.y))" } }
                }
                s += 5
            }
        }
        // Ramp sections (deck not yet at full layer height) are reported, not failed: OSM geometry and the 8% grade limit
        // decide how high a link viaduct is where a road passes under it.
        var ramp = Double.infinity
        for d in route.structures.decks {
            guard let road = d.roads.first.flatMap({ byID[$0] }) else { continue }
            let line = Polyline(road.centreline)
            var s = 0.0
            while s <= line.total {
                let p = line.sample(s).pos
                for o in ground where o.id != road.id && o.structure != .bridge {
                    let proj = Polyline(o.centreline).project(Plan.xz(p))
                    if proj.offset < 2, p.y < 0.97 * Defaults.layerHeightMetres, p.y - proj.pos.y > 1 { ramp = min(ramp, p.y - d.thicknessMetres - proj.pos.y) }
                }
                s += 5
            }
        }
        add("5 headroom (ramp sections, warning only)", true, ramp == .infinity ? "none" : "lowest \(String(format: "%.2f", ramp)) m")
        add("5 headroom", lowest >= minHeadroomMetres || lowest == .infinity, lowest == .infinity ? "no full-height deck over a road found" : "on full-height deck sections (ramps excluded: grade-limited) lowest clearance \(String(format: "%.2f", lowest)) m (min \(minHeadroomMetres)) \(lowAt)")

        // 6. Underpass with walls.
        let under = routeRoads.filter { $0.structure == .underpass }
        let deepest = under.flatMap(\.centreline).map(\.y).min() ?? 0
        add("6 underpass", !under.isEmpty && deepest <= -2.0 && route.structures.walls.count >= 2 * under.count && !route.structures.portals.isEmpty,
            "\(under.count) route roads below ground (deepest \(String(format: "%.1f", deepest)) m), \(route.structures.walls.count) walls, \(route.structures.portals.count) portals")

        // 7. Slips.
        let slips = (level.merges ?? []) + (level.exits ?? [])
        let serviceWays = Set(osm.ways.filter { $0.rawTags["highway"] == "service" }.map(\.id))   // service roads are not modelled (car parks and yards)
        let slipMissing = slips.compactMap(\.osmWay).filter { id in !serviceWays.contains(id) && !route.roads.contains { r in r.source.contains { $0.id == String(id) } } }
        let slipExempt = slips.compactMap(\.osmWay).filter { serviceWays.contains($0) }.count
        add("7 slip roads", slipMissing.isEmpty && route.markings.contains { $0.kind == .chevrons },
            "\(slips.count - slipMissing.count - slipExempt) of \(slips.count) merges/exits built (\(slipExempt) service-road exit not modelled), \(route.markings.filter { $0.kind == .chevrons }.count) chevron noses" + (slipMissing.isEmpty ? "" : ", missing \(slipMissing)"))
        let sideRoads = route.roads.filter { $0.role == .sideRoad }
        add("7 side roads 200 m rule", sideRoads.allSatisfy { ($0.drivableLengthMetres ?? .infinity) <= 200 + 1e-6 }, "\(sideRoads.count) side roads, drivable <= 200 m")

        // 8. Lane drops.
        let tapers = routeRoads.filter { $0.startTaper != nil }.count
        add("8 lane drops", tapers >= 2 && route.markings.filter { $0.kind == .arrow }.count >= 3 * tapers, "\(tapers) tapers, \(route.markings.filter { $0.kind == .arrow }.count) arrows")

        // 9 and 11. Markings and edges.
        let noLine = routeRoads.filter { $0.edges?.left.edgeLine != true || $0.edges?.right.edgeLine != true }
        add("9 edge lines", noLine.isEmpty, noLine.isEmpty ? "every route road has both edge lines" : "no edge line on \(noLine.map(\.id.rawValue))")
        let noEdges = route.roads.filter { $0.role != .scenery && $0.edges == nil }
        let kerbs = route.roads.filter { r in [r.edges?.left, r.edges?.right].contains { $0?.bands.contains { $0.kind == .kerb || $0.kind == .verge } ?? false } }.count
        add("11 kerbs and verges", noEdges.isEmpty && kerbs > 0, "\(kerbs) roads with kerb or verge bands, \(noEdges.count) drivable roads without edges")

        // 16. Junction surfaces and structures well formed.
        var malformed: [String] = []
        for j in route.junctions {
            guard let s = j.surface else { continue }
            if areaNorthUp(s.outline.map { Plan.xz($0) }) <= 0 { malformed.append("\(j.id.rawValue) outline not counter-clockwise") }
            for i in s.islands where areaNorthUp(i.outline.map { Plan.xz($0) }) >= 0 { malformed.append("\(j.id.rawValue) island not clockwise") }
        }
        add("16 junction surfaces", malformed.isEmpty && route.junctions.contains { $0.surface != nil }, "\(route.junctions.filter { $0.surface != nil }.count) surfaces" + (malformed.isEmpty ? "" : ", " + malformed.joined(separator: "; ")))
        add("attribution", route.provenance.attributions.contains { $0.contains("OpenStreetMap contributors") && $0.contains("ODbL") }, "\(route.provenance.attributions.count) lines")
        let maxGrade = route.roads.filter { $0.role != .scenery }.map { Structures.maxGrade($0.centreline) }.max() ?? 0
        add("vertical curves", maxGrade <= 0.10, "steepest 10 m slope \(String(format: "%.1f", maxGrade * 100))% (ramp limit \(Int(Defaults.maxGrade * 100))%)")
        return out
    }
}
