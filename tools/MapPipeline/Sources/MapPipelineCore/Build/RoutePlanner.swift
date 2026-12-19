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
        let starts = nearest(start, count: 40), finishes = nearest(finish, count: 40)
        let finishSet = Dictionary(uniqueKeysWithValues: finishes.map { ($0.id, $0.d) })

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
            for (f, fd) in finishSet.sorted(by: { $0.key < $1.key }) {
                guard let pd = distTo[f] else { continue }
                let cost = pd + 3 * (s.d + fd)
                if cost < (best?.cost ?? .infinity) {
                    var edges: [PathEdge] = []
                    var at = f
                    while at != s.id, let p = prev[at] { edges.append(p.edge); at = p.from }
                    best = (cost, edges.reversed(), s.d, fd)
                }
            }
        }
        guard let b = best, !b.edges.isEmpty else { throw PipelineError.build("no directed \(ref) path from the start to the finish") }
        return PlannedRoute(edges: b.edges, startSnapMetres: b.s, finishSnapMetres: b.f)
    }
}
