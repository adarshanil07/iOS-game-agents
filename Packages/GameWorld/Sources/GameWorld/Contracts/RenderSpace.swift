// Owner: technical-architect (contract). Do not edit; ask the architect.
import CoreContracts
import simd

/// The single conversion from GameCore world space (Double, see `CoreContracts/Geometry.swift`) to
/// RealityKit (Float). Same axes, so this is only precision and yaw-to-quaternion.
public enum RenderSpace {
    @inlinable public static func position(_ p: Vec3) -> SIMD3<Float> { SIMD3<Float>(Float(p.x), Float(p.y), Float(p.z)) }

    @inlinable public static func orientation(yaw: Double) -> simd_quatf { simd_quatf(angle: Float(yaw), axis: [0, 1, 0]) }

    /// Yaw about +y, then body pitch about the car's x (right) axis, then roll about its z axis (T-122 C11).
    /// Pitch positive = nose up; roll positive = right side up (counter-clockwise seen from behind). Visual only.
    @inlinable public static func orientation(yaw: Double, attitude: BodyAttitude) -> simd_quatf {
        orientation(yaw: yaw)
            * simd_quatf(angle: Float(attitude.pitch), axis: [1, 0, 0])
            * simd_quatf(angle: Float(attitude.roll), axis: [0, 0, 1])
    }

    /// Linear interpolation between the previous and current tick for smooth 120 Hz rendering.
    @inlinable public static func interpolate(_ a: Pose, _ b: Pose, alpha: Double) -> (SIMD3<Float>, simd_quatf) {
        let p = a.position + (b.position - a.position) * alpha
        let qa = orientation(yaw: a.yaw), qb = orientation(yaw: b.yaw)
        return (position(p), simd_slerp(qa, qb, Float(alpha)))
    }

    /// As `interpolate(_:_:alpha:)` with body pitch and roll (T-122 C11).
    @inlinable public static func interpolate(_ a: Pose, _ b: Pose, attitude a2: BodyAttitude, _ b2: BodyAttitude,
                                              alpha: Double) -> (SIMD3<Float>, simd_quatf) {
        let p = a.position + (b.position - a.position) * alpha
        let qa = orientation(yaw: a.yaw, attitude: a2), qb = orientation(yaw: b.yaw, attitude: b2)
        return (position(p), simd_slerp(qa, qb, Float(alpha)))
    }
}

/// Visual body pitch and roll of a car, radians (T-122 C11). Derived from GameCore's load transfer; never fed
/// back into the simulation. Signs as in `RenderSpace.orientation(yaw:attitude:)`.
public struct BodyAttitude: Hashable, Sendable {
    /// Positive = nose up.
    public var pitch: Double
    /// Positive = right side up.
    public var roll: Double
    public init(pitch: Double, roll: Double) { self.pitch = pitch; self.roll = roll }
    public static let level = BodyAttitude(pitch: 0, roll: 0)

    /// Gains are render tuning owned by GameWorld (T-109). Braking (`loadTransferLongitudinal` > 0) dips the nose;
    /// turning left (`loadTransferLateral` > 0, weight to the right) rolls the body onto its right side. Each angle
    /// is clamped to ±max. Nil dynamics (traffic, M1 cars) = `.level`.
    /// - Parameters:
    ///   - pitchPerLoad: radians of nose-down pitch per unit longitudinal load-transfer fraction.
    ///   - rollPerLoad: radians of roll towards the loaded side per unit lateral load-transfer fraction.
    public static func from(_ dynamics: VehicleDynamicsState?, pitchPerLoad: Double, rollPerLoad: Double,
                            maxPitch: Double, maxRoll: Double) -> BodyAttitude {
        guard let d = dynamics else { return .level }
        func clamp(_ v: Double, _ m: Double) -> Double { v.isFinite ? min(max(v, -abs(m)), abs(m)) : 0 }
        return BodyAttitude(pitch: clamp(-d.loadTransferLongitudinal * pitchPerLoad, maxPitch),
                            roll: clamp(-d.loadTransferLateral * rollPerLoad, maxRoll))
    }
}
