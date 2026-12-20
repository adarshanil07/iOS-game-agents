// Owner: gameplay-engineer (T-063). Lane links where one route road hands over to the next.
import CoreContracts

/// Which lane of the next road each lane of a road continues onto, found from the geometry at the joint.
public enum JointLinks {
    /// Plan-view lane centres at the start (`atEnd == false`) or end of a road, left to right. The lane offsets are
    /// measured from the centre line like `RoadGraphBuilder` does: lanes are centred on it, lane 0 leftmost.
    static func laneCentres(of road: RoadData, atEnd: Bool) -> [(x: Double, z: Double)] {
        let pts = road.centreline
        guard pts.count >= 2 else { return [] }
        let (p, q) = atEnd ? (pts[pts.count - 1], pts[pts.count - 2]) : (pts[0], pts[1])
        var dx = atEnd ? p.x - q.x : q.x - p.x, dz = atEnd ? p.z - q.z : q.z - p.z
        let length = (dx * dx + dz * dz).squareRoot()
        guard length > 1e-9 else { return [] }
        dx /= length; dz /= length
        var run = -road.lanes.reduce(0) { $0 + $1.widthMetres } / 2
        var out: [(x: Double, z: Double)] = []
        for lane in road.lanes {
            let offset = run + lane.widthMetres / 2
            run += lane.widthMetres
            out.append((p.x - dz * offset, p.z + dx * offset))
        }
        return out
    }

    static let tieMetres = 0.1

    /// One link per lane of `a`: to the lane of `b` whose centre is nearest at the joint (the lower lane on a tie).
    /// Lanes of `b` that nothing links to are new lanes; lanes of `a` that share a target are lanes that end.
    public static func links(from a: RoadData, to b: RoadData) -> [LaneLink] {
        let ends = laneCentres(of: a, atEnd: true), starts = laneCentres(of: b, atEnd: false)
        guard !ends.isEmpty, !starts.isEmpty else { return [] }
        return ends.indices.map { i in
            var best = 0
            var bestDistance = Double.infinity
            for j in starts.indices {
                let dx = ends[i].x - starts[j].x, dz = ends[i].z - starts[j].z
                let d = (dx * dx + dz * dz).squareRoot()
                // Within tieMetres is a tie (lanes centred on a road that gains or loses one lane sit half a lane from both).
                if d < bestDistance - tieMetres { bestDistance = d; best = j }
            }
            return LaneLink(from: LaneRef(road: a.id, lane: i), to: LaneRef(road: b.id, lane: best))
        }
    }
}
