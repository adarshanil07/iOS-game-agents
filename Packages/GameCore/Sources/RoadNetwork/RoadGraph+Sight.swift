// Owner: gameplay-engineer. Line of sight and cover from the air (R-POL-6). Allocation-free.
import CoreContracts

extension RoadGraph {
    /// Height margin so a car on a deck, or a camera on a roof, does not block itself.
    private static var bandMargin: Double { 0.05 }

    /// Buildings stand on the ground; only deck slabs need the margin.
    private func margin(_ s: Solid) -> Double { s.isZone ? Self.bandMargin : 0 }

    public func isUnderCover(_ position: Vec3) -> Bool {
        guard let r = solidGrid.cells(minX: position.x, minZ: position.z, maxX: position.x, maxZ: position.z) else { return false }
        for row in r.r0...r.r1 {
            for col in r.c0...r.c1 {
                let cell = row * solidGrid.cols + col
                var k = Int(solidGrid.starts[cell]); let end = Int(solidGrid.starts[cell + 1])
                while k < end {
                    let solid = solids[Int(solidGrid.items[k])]; k += 1
                    guard solid.isZone, position.y < solid.clearance, position.x >= solid.minX, position.x <= solid.maxX,
                          position.z >= solid.minZ, position.z <= solid.maxZ else { continue }
                    if contains(solid, position.x, position.z) { return true }
                }
            }
        }
        return false
    }

    /// False if a building, or the slab of a flyover, bridge or underpass, lies across the segment.
    /// A solid that contains an endpoint (a car on the deck, a roof camera) does not block.
    public func lineOfSight(from a: Vec3, to b: Vec3) -> Bool {
        guard let r = solidGrid.cells(minX: Swift.min(a.x, b.x), minZ: Swift.min(a.z, b.z),
                                      maxX: Swift.max(a.x, b.x), maxZ: Swift.max(a.z, b.z)) else { return true }
        let dy = b.y - a.y
        for row in r.r0...r.r1 {
            for col in r.c0...r.c1 {
                let cell = row * solidGrid.cols + col
                var k = Int(solidGrid.starts[cell]); let end = Int(solidGrid.starts[cell + 1])
                while k < end {
                    let solid = solids[Int(solidGrid.items[k])]; k += 1
                    if solid.maxX < Swift.min(a.x, b.x) || solid.minX > Swift.max(a.x, b.x)
                        || solid.maxZ < Swift.min(a.z, b.z) || solid.minZ > Swift.max(a.z, b.z) { continue }
                    let m = margin(solid)
                    let lo = solid.yLo + m, hi = solid.yHi - m
                    guard hi > lo else { continue }
                    var t0 = 0.0, t1 = 1.0
                    if abs(dy) < 1e-9 {
                        if a.y < lo || a.y > hi { continue }
                    } else {
                        let ta = (lo - a.y) / dy, tb = (hi - a.y) / dy
                        t0 = Swift.max(0, Swift.min(ta, tb)); t1 = Swift.min(1, Swift.max(ta, tb))
                        if t0 > t1 { continue }
                    }
                    let ax = a.x + (b.x - a.x) * t0, az = a.z + (b.z - a.z) * t0
                    let bx = a.x + (b.x - a.x) * t1, bz = a.z + (b.z - a.z) * t1
                    if endpointInside(solid, a) || endpointInside(solid, b) { continue }
                    if crosses(solid, ax, az, bx, bz) { return false }
                }
            }
        }
        return true
    }

    private func endpointInside(_ s: Solid, _ p: Vec3) -> Bool {
        p.y >= s.yLo - margin(s) && p.y <= s.yHi + margin(s)
            && p.x >= s.minX && p.x <= s.maxX && p.z >= s.minZ && p.z <= s.maxZ && contains(s, p.x, p.z)
    }

    /// Even-odd point in polygon (plan view).
    private func contains(_ s: Solid, _ x: Double, _ z: Double) -> Bool {
        let n = Int(s.count), base = Int(s.start)
        var inside = false
        var j = n - 1
        for i in 0..<n {
            let pi = solidPoints[base + i], pj = solidPoints[base + j]
            if (pi.y > z) != (pj.y > z), x < (pj.x - pi.x) * (z - pi.y) / (pj.y - pi.y) + pi.x { inside.toggle() }
            j = i
        }
        return inside
    }

    /// True if the plan segment (ax,az)-(bx,bz) touches the polygon.
    private func crosses(_ s: Solid, _ ax: Double, _ az: Double, _ bx: Double, _ bz: Double) -> Bool {
        if contains(s, ax, az) || contains(s, bx, bz) { return true }
        let n = Int(s.count), base = Int(s.start)
        var j = n - 1
        for i in 0..<n {
            let p = solidPoints[base + j], q = solidPoints[base + i]
            j = i
            let d1x = bx - ax, d1z = bz - az, d2x = q.x - p.x, d2y = q.y - p.y
            let den = d1x * d2y - d1z * d2x
            if abs(den) < 1e-12 { continue }
            let t = ((p.x - ax) * d2y - (p.y - az) * d2x) / den
            let u = ((p.x - ax) * d1z - (p.y - az) * d1x) / den
            if t >= 0, t <= 1, u >= 0, u <= 1 { return true }
        }
        return false
    }
}
