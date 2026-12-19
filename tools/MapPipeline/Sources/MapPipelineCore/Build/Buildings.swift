// Owner: map-data task (gameplay-engineer). Buildings and shop slots. Shop slots come from the level file and
// carry a spin-off id and a generic category only; OSM shop names never get this far (TagFilter drops them).
import CoreContracts
import Foundation

extension RouteBuilder {
    static func parseMetres(_ text: String?) -> Double? {
        guard let t = text?.lowercased().replacingOccurrences(of: "m", with: "").trimmingCharacters(in: .whitespaces) else { return nil }
        return Double(t)
    }

    static func category(of type: String) -> String {
        String(type.split(separator: "(", maxSplits: 1).first ?? "").trimmingCharacters(in: .whitespaces)
    }

    private struct Candidate { var id: Int64; var footprint: [Vec2]; var tags: [String: String]; var area: Double }

    static func buildings(osm: OSMData, projection: LocalProjection, banned: BannedNames, grid: PointGrid, level: LevelSection,
                          routeGrid: PointGrid, report: inout Report) -> (buildings: [BuildingData], slots: [ShopSlotData]) {
        var cands: [Candidate] = []
        for w in osm.ways {
            guard TagFilter.classify(w.rawTags, element: .way) == .building else { continue }
            var pts = w.coords.map { Plan.xz(projection.project(GeoPoint(lat: $0.lat, lon: $0.lon))) }
            if pts.count > 1, pts.first == pts.last { pts.removeLast() }
            guard pts.count >= 3 else { continue }
            var area = areaNorthUp(pts)
            if area < 0 { pts.reverse(); area = -area }
            guard area >= 4 else { continue }
            cands.append(Candidate(id: w.id, footprint: pts.map(q), tags: TagFilter.filter(w.rawTags, kind: .building, banned: banned), area: area))
        }
        // Shop slots first: each takes the nearest building within reach.
        var slots: [ShopSlotData] = []
        var slotOfBuilding: [Int64: ShopSlotID] = [:]
        var forced: Set<Int64> = []
        for s in level.shops.sorted(by: { $0.slotId < $1.slotId }) {
            let p = Plan.xz(projection.project(GeoPoint(lat: s.lat, lon: s.lon)))
            guard routeGrid.nearest(to: p, within: Defaults.shopMaxFromRouteMetres) != nil else {
                report.droppedShops.append(s.slotId); continue
            }
            var best: (d: Double, c: Candidate)?
            for c in cands {
                let d = contains(c.footprint, p) ? 0 : edgeDistance(c.footprint, p)
                if d <= Defaults.shopMatchMetres, d < (best?.d ?? .infinity) { best = (d, c) }
            }
            let road = grid.nearestPoint(to: p, within: Defaults.shopMaxFromRouteMetres + 100) ?? p
            let frontage: LineSegment
            if let b = best {
                forced.insert(b.c.id)
                if slotOfBuilding[b.c.id] == nil { slotOfBuilding[b.c.id] = ShopSlotID(s.slotId) }
                frontage = frontageEdge(b.c.footprint, toward: road)
            } else {
                let d = road - p
                let dir = d / max(length(d), 1e-9)
                let t = rightOf(dir) * 6
                frontage = LineSegment(a: q(Vec3(p.x - t.x, 0, p.y - t.y)), b: q(Vec3(p.x + t.x, 0, p.y + t.y)))
                report.notes.append("shop slot \(s.slotId): no OSM building within \(Int(Defaults.shopMatchMetres)) m, placed at the slot point")
            }
            slots.append(ShopSlotData(id: ShopSlotID(s.slotId), spinOff: SpinOffID(s.spinOffId), category: category(of: s.type),
                                      frontage: frontage, building: best.map { BuildingID("b\($0.c.id)") }))
        }
        var out: [BuildingData] = []
        for c in cands {
            let near = forced.contains(c.id) || c.footprint.contains { grid.nearest(to: $0, within: Defaults.buildingCorridorMetres) != nil }
            guard near else { continue }
            let t = c.tags
            let levels = Double(t["building:levels"] ?? "")
            let height = parseMetres(t["height"]) ?? levels.map { $0 * Defaults.storeyMetres } ?? Defaults.defaultLevels * Defaults.storeyMetres
            let base = parseMetres(t["min_height"]) ?? Double(t["building:min_level"] ?? "").map { $0 * Defaults.storeyMetres } ?? 0
            let kind = t["building"] ?? "yes"
            let material = t["building:material"] ?? ""
            let facade = material == "glass" ? "glass" : material == "brick" ? "brick"
                : (["retail", "warehouse", "industrial", "commercial", "supermarket"].contains(kind) && c.area > 600) ? "shed" : "render"
            let roof = ["flat", "gabled", "hipped"].contains(t["roof:shape"] ?? "") ? t["roof:shape"]! : "flat"
            out.append(BuildingData(id: BuildingID("b\(c.id)"), footprint: c.footprint, baseHeight: q(base), heightMetres: q(max(height, base + 2)),
                                    roof: roof, facade: facade, shopSlot: slotOfBuilding[c.id], source: [SourceRef(kind: .osmWay, id: String(c.id))]))
        }
        return (out, slots)
    }

    static func edgeDistance(_ poly: [Vec2], _ p: Vec2) -> Double {
        var best = Double.infinity
        for i in poly.indices {
            let a = poly[i], b = poly[(i + 1) % poly.count]
            let ab = b - a
            let l2 = max(ab.x * ab.x + ab.y * ab.y, 1e-12)
            let t = min(max(((p - a).x * ab.x + (p - a).y * ab.y) / l2, 0), 1)
            best = min(best, dist(p, a + ab * t))
        }
        return best
    }

    /// The footprint edge whose midpoint is nearest the road point.
    static func frontageEdge(_ poly: [Vec2], toward road: Vec2) -> LineSegment {
        var best: (d: Double, a: Vec2, b: Vec2)?
        for i in poly.indices {
            let a = poly[i], b = poly[(i + 1) % poly.count]
            let d = dist((a + b) / 2, road)
            if d < (best?.d ?? .infinity) { best = (d, a, b) }
        }
        let e = best ?? (0, poly[0], poly[1])
        return LineSegment(a: Vec3(e.a.x, 0, e.a.y), b: Vec3(e.b.x, 0, e.b.y))
    }
}
