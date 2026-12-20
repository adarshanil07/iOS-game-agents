// Owner: gameplay-engineer (T-025). Plan-view (XZ) helpers for line crossing and line of sight.
import Foundation
import CoreContracts

enum EnforcementGeometry {
    /// The point `lengthMetres / 2` ahead of the vehicle centre, along its heading.
    static func front(of vehicle: VehicleState) -> Vec3 {
        let yaw = vehicle.pose.yaw
        let half = vehicle.size.x / 2
        let p = vehicle.pose.position
        return Vec3(p.x - DMath.sin(yaw) * half, p.y, p.z - DMath.cos(yaw) * half)
    }

    /// True if the XZ segment p0 -> p1 crosses the XZ segment a -> b.
    static func crosses(from p0: Vec3, to p1: Vec3, line: LineSegment) -> Bool {
        func cross(_ ax: Double, _ az: Double, _ bx: Double, _ bz: Double) -> Double { ax * bz - az * bx }
        let rx = p1.x - p0.x, rz = p1.z - p0.z
        let sx = line.b.x - line.a.x, sz = line.b.z - line.a.z
        let denom = cross(rx, rz, sx, sz)
        guard abs(denom) > 1e-12 else { return false }
        let qx = line.a.x - p0.x, qz = line.a.z - p0.z
        let t = cross(qx, qz, sx, sz) / denom
        let u = cross(qx, qz, rx, rz) / denom
        return t > 0 && t <= 1 && u >= 0 && u <= 1   // half-open in t: a crossing exactly on a tick boundary counts once
    }

    /// True if the XZ segment from -> to passes through the vehicle's footprint rectangle.
    static func segment(from: Vec3, to: Vec3, hits vehicle: VehicleState) -> Bool {
        let yaw = vehicle.pose.yaw
        let fx = -DMath.sin(yaw), fz = -DMath.cos(yaw)          // forward
        let rx = DMath.cos(yaw), rz = -DMath.sin(yaw)           // right
        func local(_ p: Vec3) -> (Double, Double) {
            let dx = p.x - vehicle.pose.position.x, dz = p.z - vehicle.pose.position.z
            return (dx * rx + dz * rz, dx * fx + dz * fz)
        }
        let (x0, z0) = local(from), (x1, z1) = local(to)
        let halfW = vehicle.size.y / 2, halfL = vehicle.size.x / 2
        var tMin = 0.0, tMax = 1.0
        return clip(x0, x1 - x0, halfW, &tMin, &tMax) && clip(z0, z1 - z0, halfL, &tMin, &tMax)
    }

    /// Slab test on one axis: narrows [tMin, tMax] to where start + t * delta lies within +-half. False if empty.
    private static func clip(_ start: Double, _ delta: Double, _ half: Double, _ tMin: inout Double, _ tMax: inout Double) -> Bool {
        if abs(delta) < 1e-12 { return abs(start) <= half }
        var t0 = (-half - start) / delta, t1 = (half - start) / delta
        if t0 > t1 { swap(&t0, &t1) }
        tMin = max(tMin, t0); tMax = min(tMax, t1)
        return tMin <= tMax
    }
}
