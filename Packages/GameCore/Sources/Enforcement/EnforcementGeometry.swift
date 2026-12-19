// Owner: gameplay-engineer (T-025). Plan-view (XZ) helpers for line crossing and line of sight.
import Foundation
import CoreContracts

enum EnforcementGeometry {
    /// The point `lengthMetres / 2` ahead of the vehicle centre, along its heading.
    static func front(of vehicle: VehicleState) -> Vec3 {
        let yaw = vehicle.pose.yaw
        let half = vehicle.size.x / 2
        let p = vehicle.pose.position
        return Vec3(p.x - sin(yaw) * half, p.y, p.z - cos(yaw) * half)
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
        let fx = -sin(yaw), fz = -cos(yaw)          // forward
        let rx = cos(yaw), rz = -sin(yaw)           // right
        func local(_ p: Vec3) -> (Double, Double) {
            let dx = p.x - vehicle.pose.position.x, dz = p.z - vehicle.pose.position.z
            return (dx * rx + dz * rz, dx * fx + dz * fz)
        }
        let (x0, z0) = local(from), (x1, z1) = local(to)
        let halfW = vehicle.size.y / 2, halfL = vehicle.size.x / 2
        var tMin = 0.0, tMax = 1.0
        for (p0, d, h) in [(x0, x1 - x0, halfW), (z0, z1 - z0, halfL)] {
            if abs(d) < 1e-12 {
                if abs(p0) > h { return false }
            } else {
                var t0 = (-h - p0) / d, t1 = (h - p0) / d
                if t0 > t1 { swap(&t0, &t1) }
                tMin = max(tMin, t0); tMax = min(tMax, t1)
                if tMin > tMax { return false }
            }
        }
        return true
    }
}
