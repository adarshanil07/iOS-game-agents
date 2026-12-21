// Owner: map-data task (gameplay-engineer). T-097: edge profiles (shoulder, kerb, footway, verge, barrier) by road
// class and structure, and carriageway pairing with the central reservation (T-092 §2, D-A23).
import CoreContracts
import Foundation

enum RoadEdges {
    static let stripMetres = 0.0          // no marginal strip: a paved band would widen the drivable edges (and the lines and cameras built from them)
    static let kerbMetres = 0.15
    static let kerbHeight = 0.12
    static let footwayMetres = 2.0
    static let pairMaxGapMetres = 40.0    // carriageways further apart than this are not one dual carriageway
    static let barrierWithinMetres = 15.0 // world.json centralReservation.continuousWhereCarriagewaysWithinMetres
    static let narrowReservationMetres = 3.0
    static let pairMinOverlap = 0.3

    static func band(_ kind: EdgeBand.Kind, _ width: Double, _ height: Double = 0) -> EdgeBand? {
        EdgeBand(kind: kind, widthMetres: width, heightMetres: height)
    }

    private static func walk(_ w: DWay, cls: RoadClass, left: Bool) -> Bool {
        switch w.tags["sidewalk"] ?? "" {
        case "both", "yes": return true
        case "left": return left
        case "right": return !left
        case "no", "none", "separate": return false
        default: return cls == .residential || cls == .tertiary || cls == .secondary || cls == .primary
        }
    }

    private static func make(_ bands: [EdgeBand?], line: Bool, barrier: BarrierPlacement? = nil) -> EdgeSide {
        EdgeSide(edgeLine: line, bands: bands.compactMap { $0 }, barrier: barrier)
    }

    /// The profile one side of a road gets from its class and structure (central reservations are set by `pair`).
    static func side(_ w: DWay, cls: RoadClass, structure: RoadData.Structure, left: Bool) -> EdgeSide {
        switch structure {
        case .bridge:
            return make([band(.strip, stripMetres)], line: true, barrier: BarrierPlacement(kind: .parapet, offsetMetres: 0.6, heightMetres: 1.1))
        case .tunnel, .underpass:
            return make([band(.strip, stripMetres)], line: true, barrier: BarrierPlacement(kind: .wall, offsetMetres: 1.0, heightMetres: 3.0))
        case .ground:
            let walks = walk(w, cls: cls, left: left)
            let pavement: [EdgeBand?] = [band(.kerb, kerbMetres, kerbHeight), band(.footway, footwayMetres, kerbHeight)]
            switch cls {
            case .motorway, .trunk: return make([band(.strip, stripMetres)] + (walks ? pavement : [band(.verge, 4.0)]), line: true)
            case .primary: return make((walks ? pavement : [band(.verge, 3.0)]), line: true)
            case .slip: return make([band(.verge, 2.5)], line: true)
            default: return make(walks ? pavement : [band(.verge, 1.5)], line: false)
            }
        }
    }

    static func profile(_ w: DWay, cls: RoadClass, structure: RoadData.Structure) -> EdgeProfile {
        EdgeProfile(left: side(w, cls: cls, structure: structure, left: true), right: side(w, cls: cls, structure: structure, left: false))
    }

    // MARK: Pairing

    struct Pairing: Sendable {
        var partner: [RoadID: RoadID] = [:]
        var width: [RoadID: Double] = [:]
        /// Spans (start, end metres along the road) where the partner is within `barrierWithinMetres`.
        var barrierSpans: [RoadID: [(Double, Double)]] = [:]
    }

    /// Pairs each route and opposing road with the antiparallel carriageway of the same `ref` (< 40 m away) it overlaps
    /// most, then writes `pairedRoad`, `reservationWidthMetres` and the right-hand (reservation side) edge profile.
    static func pair(_ roads: inout [RoadData], barriers: inout [BarrierData]) -> Pairing {
        var result = Pairing()
        let idx = roads.indices.filter { roads[$0].role == .route || roads[$0].role == .opposing }
        let lines = Dictionary(uniqueKeysWithValues: idx.map { (roads[$0].id, Polyline(roads[$0].centreline)) })
        func half(_ r: RoadData) -> Double { r.lanes.reduce(0) { $0 + $1.widthMetres } / 2 }
        struct Sample { var along: Double; var gap: Double }
        for i in idx {
            let a = roads[i]
            guard let la = lines[a.id], la.total > 5 else { continue }
            var best: (id: RoadID, near: Int, samples: [Sample])?
            for j in idx where roads[j].id != a.id && (roads[j].role != a.role) && roads[j].ref == a.ref {
                guard let lb = lines[roads[j].id] else { continue }
                var near = 0
                var samples: [Sample] = []
                var s = 0.0
                while s <= la.total {
                    let p = la.sample(s)
                    let pr = lb.project(Plan.xz(p.pos))
                    if pr.offset < pairMaxGapMetres {
                        let dirB = lb.sample(pr.along).dir
                        if p.dir.x * dirB.x + p.dir.y * dirB.y < -0.5 {
                            // The reservation must be on the right of travel (UK, driving on the left).
                            let rel = Plan.xz(pr.pos) - Plan.xz(p.pos)
                            let r = rightNormal(p.dir)
                            if rel.x * r.x + rel.y * r.y > 0 {
                                near += 1
                                samples.append(Sample(along: s, gap: pr.offset - half(a) - half(roads[j])))
                            }
                        }
                    }
                    s += 10
                }
                if near > (best?.near ?? 0) { best = (roads[j].id, near, samples) }
            }
            guard let b = best, Double(b.near) >= pairMinOverlap * (la.total / 10) else { continue }
            let gaps = b.samples.map(\.gap).sorted()
            let width = max(0, gaps[gaps.count / 2])
            result.partner[a.id] = b.id
            result.width[a.id] = q(width)
            // Spans where the gap is within the barrier distance, merged across single missing samples.
            var spans: [(Double, Double)] = []
            for s in b.samples where s.gap <= barrierWithinMetres {
                if let last = spans.last, s.along - last.1 <= 20 { spans[spans.count - 1].1 = s.along } else { spans.append((s.along, s.along)) }
            }
            result.barrierSpans[a.id] = spans
        }
        for i in idx {
            let id = roads[i].id
            guard let partner = result.partner[id], let width = result.width[id] else { continue }
            roads[i].pairedRoad = partner
            roads[i].reservationWidthMetres = width
            guard var edges = roads[i].edges else { continue }
            let structure = roads[i].structure
            let spans = result.barrierSpans[id] ?? []
            let wholeRoad = spans.count == 1 && spans[0].0 <= 10 && spans[0].1 >= lines[id]!.total - 10
            let halfGap = width / 2
            if structure == .ground {
                let strip = min(stripMetres, halfGap)
                var bands: [EdgeBand] = []
                if strip > 0, let s = band(.strip, strip) { bands.append(s) }
                if halfGap - strip > 0.05, let v = band(.verge, halfGap - strip) { bands.append(v) }
                let kind: BarrierKind = width < narrowReservationMetres ? .concreteStep : .steelBeam
                let height = kind == .concreteStep ? 0.8 : 0.7
                let placement = wholeRoad ? BarrierPlacement(kind: kind, offsetMetres: halfGap, heightMetres: height) : nil
                edges.right = EdgeSide(edgeLine: true, bands: bands, barrier: placement)
                if !wholeRoad, !spans.isEmpty {
                    // Continuous barrier only over the spans where the carriageways are close: a free-standing line.
                    for (from, to) in spans where to - from >= 5 {
                        let line = offsetPolyline(Polyline(roads[i].centreline).slice(from: from, to: to), by: half(roads[i]) + halfGap)
                        let mid = line[line.count / 2]
                        let dup = barriers.contains { b in b.line.contains { dist(Plan.xz($0), Plan.xz(mid)) < 1.0 } }
                        if line.count >= 2, !dup { barriers.append(BarrierData(kind: kind, line: line.map(q), heightMetres: height,
                                                                         source: roads[i].source)) }
                    }
                }
            }
            roads[i].edges = edges
        }
        return result
    }
}
