// Owner: map-data task (gameplay-engineer). Side roads and slips: R-SIDE-1 says each is drivable for
// `world.json: sideRoads.drivableLengthMetres` (or until just before the next junction, never below the
// minimum) and is then blocked. Roads are oriented away from the route.
import CoreContracts
import Foundation

struct SideRoadChain: Sendable {
    var id: String
    var seedNode: Int64
    var firstWay: Int64
    var wayIDs: [Int64]
    var points: [Vec3]
    /// OSM node ids of `points`, same order (scenery selection needs to know which nodes a road already covers).
    var nodes: [Int64] = []
    var drivable: Double
    /// True when the cut is at a junction or a natural end rather than at the full 200 m.
    var shortCut: Bool
}

enum SideRoads {
    /// Builds all chains seeded at `seeds` (node ids on the route, opposing carriageway and junction rings).
    /// `excluded` ways (the route, opposing and ring ways) are never part of a chain.
    static func build(model: RoadModel, seeds: [Int64], excluded: Set<Int64>, tuning: BuildTuning) -> [SideRoadChain] {
        var chains: [SideRoadChain] = []
        var used = excluded
        for seed in seeds.sorted() {
            for wid in model.nodeWays[seed] ?? [] where !used.contains(wid) {
                guard let w = model.ways[wid] else { continue }
                var made = false
                for idx in w.nodes.indices where w.nodes[idx] == seed {
                    for step in [1, -1] where idx + step >= 0 && idx + step < w.nodes.count {
                        if let c = walk(model: model, seed: seed, way: wid, index: idx, step: step, excluded: excluded, tuning: tuning) {
                            chains.append(c); made = true
                        }
                    }
                }
                if made { used.insert(wid) }
            }
        }
        return chains
    }

    private static func walk(model: RoadModel, seed: Int64, way startWay: Int64, index startIdx: Int, step startStep: Int,
                             excluded: Set<Int64>, tuning: BuildTuning) -> SideRoadChain? {
        let limit = tuning.drivableLengthMetres, minLen = tuning.minDrivableLengthMetres
        var wid = startWay, idx = startIdx, step = startStep
        var pts = [model.point(wid, idx)]
        var nodeIDs: [Int64] = [model.ways[wid]?.nodes[idx] ?? 0]
        var ways = [wid]
        var d = 0.0
        var cut: Double?
        var end = Double.infinity
        var visited: Set<Int64> = [startWay]
        var short = false

        while true {
            guard let w = model.ways[wid] else { break }
            var next = idx + step
            if next < 0 || next >= w.nodes.count {
                // End of this way: continue onto the straightest other way at this node, if any.
                let node = w.nodes[idx]
                let candidates = (model.nodeWays[node] ?? []).filter { !excluded.contains($0) && !visited.contains($0) }
                guard let nextWay = straightest(model: model, from: w, at: idx, step: step, candidates: candidates, node: node) else { break }
                guard let nw = model.ways[nextWay.way] else { break }
                visited.insert(nextWay.way); ways.append(nextWay.way)
                wid = nextWay.way; idx = nextWay.index; step = nextWay.step
                next = idx + step
                if next < 0 || next >= nw.nodes.count { break }
            }
            guard let cw = model.ways[wid] else { break }
            let from = pts[pts.count - 1]
            let to = model.point(wid, next)
            d += dist(Plan.xz(from), Plan.xz(to))
            pts.append(to)
            idx = next
            let node = cw.nodes[idx]
            nodeIDs.append(node)
            if cut == nil {
                if d >= limit { cut = limit; end = limit + tuning.sceneryBeyondBlockMetres }
                else if d >= minLen, model.isJunction(node) {
                    cut = max(minLen, d - Defaults.blockSetbackMetres); end = d; short = true
                }
            }
            if d >= end { break }
        }
        let line = Polyline(pts)
        guard line.total >= Defaults.minSideRoadMetres else { return nil }
        let drivable = cut ?? line.total
        if cut == nil { short = true }
        let finalEnd = min(end, line.total)
        // End on the first node at or past the cut (not mid-segment) so the scenery road that continues starts on a node.
        var keep = pts.count
        for i in pts.indices where line.cum[i] >= finalEnd - 1e-6 { keep = i + 1; break }
        let trimmed = Polyline(Array(pts[..<keep]))
        return SideRoadChain(id: "sd\(startWay)_\(seed)_\(startStep > 0 ? "f" : "b")", seedNode: seed, firstWay: startWay, wayIDs: ways,
                             points: trimmed.pts, nodes: Array(nodeIDs[..<keep]), drivable: min(drivable, trimmed.total), shortCut: short)
    }

    /// The candidate way leaving `node` with the smallest turn from the way we arrive on.
    private static func straightest(model: RoadModel, from w: DWay, at idx: Int, step: Int, candidates: [Int64], node: Int64)
        -> (way: Int64, index: Int, step: Int)? {
        let prevI = idx - step
        guard prevI >= 0, prevI < w.xz.count else { return nil }
        let arrive = w.xz[idx] - w.xz[prevI]
        let al = max(length(arrive), 1e-9)
        var best: (score: Double, way: Int64, index: Int, step: Int)?
        for cid in candidates.sorted() {
            guard let c = model.ways[cid] else { continue }
            for i in c.nodes.indices where c.nodes[i] == node {
                for s in [1, -1] where i + s >= 0 && i + s < c.nodes.count {
                    let leave = c.xz[i + s] - c.xz[i]
                    let cosv = (arrive.x * leave.x + arrive.y * leave.y) / (al * max(length(leave), 1e-9))
                    if cosv > (best?.score ?? -2) { best = (cosv, cid, i, s) }
                }
            }
        }
        return best.map { ($0.way, $0.index, $0.step) }
    }
}
