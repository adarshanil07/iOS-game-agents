// Owner: map-data task (gameplay-engineer). T-097: pavement markings as polygons in plan view: chevron gores at slip
// merges and diverges, lane-drop arrows before each taper, give-way lines at side-road mouths (GDD 12.4 items 7-9).
import CoreContracts
import Foundation

enum MarkingsV2 {
    static let goreStartGapMetres = 0.5
    static let goreEndGapMetres = 4.0
    static let goreSearchMetres = 120.0
    static let goreMinLengthMetres = 12.0
    static let arrowCount = 3, arrowSpacingMetres = 40.0, arrowFirstBeforeMetres = 150.0
    static let arrowLengthMetres = 5.0, arrowWidthMetres = 0.9, arrowTurnDegrees = 20.0
    static let giveWayDepthMetres = 0.4, giveWaySetbackMetres = 1.5

    static func rect(_ centre: Vec3, dir: Vec2, length: Double, width: Double) -> [Vec3] {
        let n = rightNormal(dir)
        let a = Vec2(centre.x, centre.z)
        return [(-0.5, -0.5), (0.5, -0.5), (0.5, 0.5), (-0.5, 0.5)].map { f in
            let p = a + dir * (f.0 * length) + n * (f.1 * width)
            return q(Vec3(p.x, centre.y, p.y))
        }
    }

    /// Chevron polygons in the nose between a slip road and the carriageway it leaves or joins.
    static func chevrons(roads: [RoadData]) -> [MarkingData] {
        let owners = roads.filter { $0.role == .route || $0.role == .opposing || $0.role == .junction }
        let lines = Dictionary(uniqueKeysWithValues: owners.map { ($0.id, Polyline($0.centreline)) })
        var out: [MarkingData] = []
        for slip in roads where slip.role == .sideRoad && slip.centreline.count >= 2 {
            let start = slip.centreline[0]
            guard let owner = owners.first(where: { (lines[$0.id]?.project(Plan.xz(start)).offset ?? 99) < 1.0 && abs(($0.centreline.first?.y ?? 0) - start.y) < 3 }),
                  let ol = lines[owner.id] else { continue }
            let sl = Polyline(slip.centreline)
            let hwS = JunctionSurfaces.halfWidth(slip), hwO = JunctionSurfaces.halfWidth(owner)
            var inner: [Vec3] = [], outer: [Vec3] = []
            var s = 0.0
            var started = false, done = false
            while s <= min(sl.total, goreSearchMetres) {
                let p = sl.sample(s).pos
                let pr = ol.project(Plan.xz(p))
                let d = pr.offset
                let gap = d - hwS - hwO
                if gap >= goreStartGapMetres { started = true }
                if started {
                    let e = (Plan.xz(pr.pos) - Plan.xz(p)) / max(d, 1e-9)
                    inner.append(q(Vec3(p.x + e.x * hwS, p.y, p.z + e.y * hwS)))
                    outer.append(q(Vec3(pr.pos.x - e.x * hwO, p.y, pr.pos.z - e.y * hwO)))
                    if gap >= goreEndGapMetres { done = true; break }
                }
                s += 3
            }
            guard done, inner.count >= 3 else { continue }
            let gl = Polyline(inner)
            guard gl.total >= goreMinLengthMetres else { continue }
            var outline = inner + outer.reversed()
            if areaNorthUp(outline.map { Plan.xz($0) }) < 0 { outline.reverse() }
            out.append(MarkingData(kind: .chevrons, outline: outline, source: slip.source))
        }
        return out
    }

    /// Three lane-ends arrows in the left lane, starting 150 m before each lane drop.
    static func laneDropArrows(roads: [RoadData], routeOrder: [RoadID]) -> [MarkingData] {
        var out: [MarkingData] = []
        let byID = Dictionary(uniqueKeysWithValues: roads.map { ($0.id, $0) })
        for (i, id) in routeOrder.enumerated().dropFirst() {
            guard let road = byID[id], road.startTaper != nil, let prev = byID[routeOrder[i - 1]] else { continue }
            let line = Polyline(prev.centreline)
            let hw = prev.lanes.reduce(0) { $0 + $1.widthMetres } / 2
            for k in 0..<arrowCount {
                let s = line.total - arrowFirstBeforeMetres + Double(k) * arrowSpacingMetres
                guard s > 5, s < line.total - 5 else { continue }
                let at = line.sample(s)
                let lane = prev.lanes[0].widthMetres
                let off = rightNormal(at.dir) * (-hw + lane / 2)
                let centre = Vec3(at.pos.x + off.x, at.pos.y, at.pos.z + off.y)
                // A forward arrow turned a little to the left (the lane ends on that side).
                let turn = -arrowTurnDegrees * .pi / 180
                let dir = Vec2(at.dir.x * cos(turn) - at.dir.y * sin(turn), at.dir.x * sin(turn) + at.dir.y * cos(turn))
                let n = rightNormal(dir)
                let L = arrowLengthMetres, W = arrowWidthMetres
                func pt(_ along: Double, _ across: Double) -> Vec3 {
                    q(Vec3(centre.x + dir.x * along + n.x * across, centre.y, centre.z + dir.y * along + n.y * across))
                }
                let shape = [pt(-L / 2, -W / 6), pt(L * 0.1, -W / 6), pt(L * 0.1, -W / 2), pt(L / 2, 0), pt(L * 0.1, W / 2), pt(L * 0.1, W / 6), pt(-L / 2, W / 6)]
                out.append(MarkingData(kind: .arrow, outline: shape, source: road.source))
            }
        }
        return out
    }

    /// A give-way line across a side road just outside the carriageway it joins.
    static func giveWayLine(side: BuiltRoad, ownerHalfWidth: Double) -> MarkingData? {
        let at = side.line.sample(ownerHalfWidth + giveWaySetbackMetres)
        guard side.line.total > ownerHalfWidth + giveWaySetbackMetres + 1 else { return nil }
        let width = side.data.lanes.reduce(0) { $0 + $1.widthMetres }
        return MarkingData(kind: .giveWayLine, outline: rect(at.pos, dir: at.dir, length: giveWayDepthMetres, width: width), source: side.data.source)
    }
}
