// Owner: technical-architect (contract). Do not edit; ask the architect.
import CoreContracts
import simd

/// The single conversion from GameCore world space (Double, see `CoreContracts/Geometry.swift`) to
/// RealityKit (Float). Same axes, so this is only precision and yaw-to-quaternion.
public enum RenderSpace {
    @inlinable public static func position(_ p: Vec3) -> SIMD3<Float> { SIMD3<Float>(Float(p.x), Float(p.y), Float(p.z)) }

    @inlinable public static func orientation(yaw: Double) -> simd_quatf { simd_quatf(angle: Float(yaw), axis: [0, 1, 0]) }

    /// Linear interpolation between the previous and current tick for smooth 120 Hz rendering.
    @inlinable public static func interpolate(_ a: Pose, _ b: Pose, alpha: Double) -> (SIMD3<Float>, simd_quatf) {
        let p = a.position + (b.position - a.position) * alpha
        let qa = orientation(yaw: a.yaw), qb = orientation(yaw: b.yaw)
        return (position(p), simd_slerp(qa, qb, Float(alpha)))
    }
}
