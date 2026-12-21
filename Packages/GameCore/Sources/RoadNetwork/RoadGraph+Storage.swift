// Owner: gameplay-engineer. Flat, allocation-free storage behind RoadGraph queries.
import CoreContracts

/// One straight piece of a road centre line (plan view, with height). Queries touch only these.
struct Segment: Sendable {
    var ax: Double, az: Double, ay: Double
    var bx: Double, bz: Double, by: Double
    /// Unit direction in plan.
    var dx: Double, dz: Double
    var len: Double
    /// Length that is drivable (side-road blocks cut the road short).
    var usable: Double
    /// Distance along the road at the segment start.
    var cum: Double
    var yaw: Double
    /// Mitre vectors (offset of a lane line per metre of lateral offset, right of travel) at the segment start and end. They are shared
    /// with the neighbouring segments, so offset lane lines have no gap or overlap at a corner (RoadOffset).
    var mitreAx: Double, mitreAz: Double, mitreBx: Double, mitreBz: Double
    var road: Int32
    var isRoute: Bool
    /// Road edges as offsets from the centre line, positive = right of travel.
    var leftEdge: Double
    var rightEdge: Double
    /// Lane centre offsets live in `RoadGraph.laneOffsets[laneStart ..< laneStart + laneCount]`.
    var laneStart: Int32
    var laneCount: Int32
    /// Extra surface at the road start; nil once this piece starts at or past the end of the taper.
    var taper: StartTaper?
    /// Sum of the lane widths (the edges without any taper).
    var width: Double { rightEdge - leftEdge }
}

struct StopRef: Sendable { var id: SignalID; var distance: Double }

struct RoadRecord: Sendable {
    var id: RoadID
    var role: RoadRole
    var firstSegment: Int
    var segmentCount: Int
    var length: Double
    var drivableLength: Double
    var lanes: [LaneInfo]
    var laneOffsets: [Double]
    var limits: [LimitSpan]
    /// Metres along the route at the start of this road (route roads only).
    var routeOffset: Double?
    var successors: [[LaneRef]]
    var stop: StopRef?
    /// Format 2 edge profile (bands beyond the lanes, edge lines, barriers); nil for format 1 roads.
    var edges: EdgeProfile?
}

/// A plan-view polygon with a height band: a building, or the slab of a flyover / bridge / underpass.
struct Solid: Sendable {
    var start: Int32
    var count: Int32
    var minX: Double, minZ: Double, maxX: Double, maxZ: Double
    var yLo: Double, yHi: Double
    /// Zones only: positions below this height inside the outline are under cover.
    var clearance: Double
    var isZone: Bool
}

struct Box { var minX: Double, minZ: Double, maxX: Double, maxZ: Double }

/// Uniform grid in compressed-row form: item indexes per cell, no per-query allocation.
struct SpatialGrid: Sendable {
    let minX: Double, minZ: Double, cell: Double
    let cols: Int, rows: Int
    let starts: ContiguousArray<Int32>
    let items: ContiguousArray<Int32>

    init(boxes: [Box?], cell: Double) {
        var lo = Vec2(Double.infinity, Double.infinity), hi = Vec2(-Double.infinity, -Double.infinity)
        for case let b? in boxes {
            lo = Vec2(Swift.min(lo.x, b.minX), Swift.min(lo.y, b.minZ)); hi = Vec2(Swift.max(hi.x, b.maxX), Swift.max(hi.y, b.maxZ))
        }
        if !lo.x.isFinite { lo = .zero; hi = .zero }
        self.cell = cell; minX = lo.x; minZ = lo.y
        cols = Swift.max(1, Int(((hi.x - lo.x) / cell).rounded(.down)) + 1)
        rows = Swift.max(1, Int(((hi.y - lo.y) / cell).rounded(.down)) + 1)
        var counts = [Int32](repeating: 0, count: cols * rows + 1)
        let c = cols, r = rows, mx = lo.x, mz = lo.y
        func range(_ b: Box) -> (Int, Int, Int, Int) {
            (Swift.max(0, Int(((b.minX - mx) / cell).rounded(.down))), Swift.min(c - 1, Int(((b.maxX - mx) / cell).rounded(.down))),
             Swift.max(0, Int(((b.minZ - mz) / cell).rounded(.down))), Swift.min(r - 1, Int(((b.maxZ - mz) / cell).rounded(.down))))
        }
        for case let b? in boxes {
            let (c0, c1, r0, r1) = range(b)
            if c0 > c1 || r0 > r1 { continue }
            for rr in r0...r1 { for cc in c0...c1 { counts[rr * c + cc + 1] += 1 } }
        }
        for i in 1..<counts.count { counts[i] += counts[i - 1] }
        var fill = counts
        var out = ContiguousArray<Int32>(repeating: 0, count: Int(counts[counts.count - 1]))
        for (i, ob) in boxes.enumerated() {
            guard let b = ob else { continue }
            let (c0, c1, r0, r1) = range(b)
            if c0 > c1 || r0 > r1 { continue }
            for rr in r0...r1 { for cc in c0...c1 {
                let k = rr * c + cc
                out[Int(fill[k])] = Int32(i); fill[k] += 1
            } }
        }
        starts = ContiguousArray(counts); items = out
    }

    /// Cell range overlapping the box, clamped to the grid; nil when entirely outside.
    @inline(__always)
    func cells(minX x0: Double, minZ z0: Double, maxX x1: Double, maxZ z1: Double) -> (c0: Int, c1: Int, r0: Int, r1: Int)? {
        let c0 = Int(((x0 - minX) / cell).rounded(.down)), c1 = Int(((x1 - minX) / cell).rounded(.down))
        let r0 = Int(((z0 - minZ) / cell).rounded(.down)), r1 = Int(((z1 - minZ) / cell).rounded(.down))
        if c1 < 0 || r1 < 0 || c0 >= cols || r0 >= rows { return nil }
        return (Swift.max(0, c0), Swift.min(cols - 1, c1), Swift.max(0, r0), Swift.min(rows - 1, r1))
    }
}

/// A junction's paved polygon (format 2) with its islands, as ranges into `RoadGraph.junctionPoints` / `junctionIslands`.
struct JunctionArea: Sendable {
    var junction: Int32
    var pointStart: Int32, pointCount: Int32
    var islandStart: Int32, islandCount: Int32
    /// Surface height at the outline's centroid (`cx`, `cz`); `gx`, `gz` are the slope of the least-squares plane through the outline
    /// (metres of height per metre in x and z), so a junction on a hill is not flat.
    var y: Double
    var cx = 0.0, cz = 0.0, gx = 0.0, gz = 0.0
    var kerbHeight: Double
}

extension JunctionArea {
    /// Height of the junction plane above (x, z).
    func height(_ x: Double, _ z: Double) -> Double { y + gx * (x - cx) + gz * (z - cz) }
}

struct IslandArea: Sendable {
    var pointStart: Int32, pointCount: Int32
    var raised: Bool
}

/// One straight piece of a barrier line (plan view with base height).
struct BarrierSeg: Sendable {
    var ax: Double, az: Double, ay: Double
    var bx: Double, bz: Double, by: Double
    var kind: BarrierKind
    var height: Double
    /// Plan unit normal of the face that points away from the solid side (islands: out of the island; others: left of travel).
    var nx: Double, nz: Double
}
