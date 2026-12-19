// Owner: map-data task (gameplay-engineer). Finds the carriageway a run follows: the shortest directed path
// along the named trunk road (A406 by `ref`) between the points nearest the level's start and finish.
import CoreContracts
import Foundation

struct PathEdge: Sendable { var way: Int64; var from: Int; var to: Int }

struct PlannedRoute: Sendable {
    var edges: [PathEdge]
    var startSnapMetres: Double
    var finishSnapMetres: Double
}

enum RoutePlanner {
    static func plan(model: RoadModel, ref: String, start: Vec2, finish: Vec2) throws -> PlannedRoute {
        // Directed edges over trunk ways carrying `ref`.
        struct Edge { var to: Int64; var way: Int64; var from: Int; var toIdx: Int; var len: Double }
        var adj: [Int64: [Edge]] = [:]
        var vertices: [Int64] = []
        for id in model.sortedIDs {
            guard let w = model.ways[id], w.highway == "trunk", w.ref == ref else { continue }
            for i in 1..<w.nodes.count {
                let l = dist(w.xz[i], w.xz[i - 1])
                adj[w.nodes[i - 1], default: []].append(Edge(to: w.nodes[i], way: id, from: i - 1, toIdx: i, len: l))
                if !w.oneway { adj[w.nodes[i], default: []].append(Edge(to: w.nodes[i - 1], way: id, from: i, toIdx: i - 1, len: l)) }
            }
            vertices.append(contentsOf: w.nodes)
        }
        guard !adj.isEmpty else { throw PipelineError.build("no trunk ways with ref \(ref) in the OSM cache") }
        let uniq = Array(Set(vertices)).sorted()
        func nearest(_ p: Vec2, count: Int) -> [(id: Int64, d: Double)] {
            uniq.map { (id: $0, d: dist(model.nodePos[$0] ?? .zero, p)) }
                .sorted { ($0.d, $0.id) < ($1.d, $1.id) }.prefix(count).map { $0 }
        }
        let starts = nearest(start, count: 40)
        // The finish is a directed edge, not a node: the route runs through the segment the finish projects onto and
        // the builder trims the last road at the projected point, so the route can end mid-segment.
        var finishEdges: [(from: Int64, edge: Edge, d: Double)] = []
        for from in adj.keys.sorted() {
            for e in adj[from] ?? [] {
                let a = model.nodePos[from] ?? .zero, b = model.nodePos[e.to] ?? .zero
                finishEdges.append((from, e, segmentDistance(finish, a, b)))
            }
        }
        finishEdges.sort { ($0.d, $0.edge.way, $0.edge.from, $0.from) < ($1.d, $1.edge.way, $1.edge.from, $1.from) }
        finishEdges = Array(finishEdges.prefix(40))

        var best: (cost: Double, edges: [PathEdge], s: Double, f: Double)?
        for s in starts {
            // Dijkstra from s; small graph, so a linear scan for the minimum is fine and deterministic.
            var distTo: [Int64: Double] = [s.id: 0]
            var prev: [Int64: (from: Int64, edge: PathEdge)] = [:]
            var done: Set<Int64> = []
            while let cur = distTo.filter({ !done.contains($0.key) }).min(by: { ($0.value, $0.key) < ($1.value, $1.key) }) {
                done.insert(cur.key)
                for e in adj[cur.key] ?? [] {
                    let nd = cur.value + e.len
                    if nd < (distTo[e.to] ?? .infinity) {
                        distTo[e.to] = nd
                        prev[e.to] = (cur.key, PathEdge(way: e.way, from: e.from, to: e.toIdx))
                    }
                }
            }
            for f in finishEdges {
                guard let pd = distTo[f.from] else { continue }
                let cost = pd + f.edge.len + 3 * (s.d + f.d)
                if cost < (best?.cost ?? .infinity) {
                    var edges: [PathEdge] = []
                    var at = f.from
                    while at != s.id, let p = prev[at] { edges.append(p.edge); at = p.from }
                    edges.reverse()
                    edges.append(PathEdge(way: f.edge.way, from: f.edge.from, to: f.edge.toIdx))
                    best = (cost, edges, s.d, f.d)
                }
            }
        }
        guard let b = best, !b.edges.isEmpty else { throw PipelineError.build("no directed \(ref) path from the start to the finish") }
        return PlannedRoute(edges: b.edges, startSnapMetres: b.s, finishSnapMetres: b.f)
    }

    /// Distance from `p` to the segment a-b.
    static func segmentDistance(_ p: Vec2, _ a: Vec2, _ b: Vec2) -> Double {
        let ab = b - a
        let l2 = max(ab.x * ab.x + ab.y * ab.y, 1e-12)
        let t = min(max(((p - a).x * ab.x + (p - a).y * ab.y) / l2, 0), 1)
        return dist(p, a + ab * t)
    }
}
