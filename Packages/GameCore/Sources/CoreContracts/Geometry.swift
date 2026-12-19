// Owner: technical-architect (contract). Do not edit; ask the architect.

/// World-space conventions shared by GameCore, the map pipeline and GameWorld.
///
/// - 1 unit = 1 metre, map at 1:1 (`world.json: mapScale`).
/// - Right-handed, Y up, matching RealityKit: +X = east, +Y = up, -Z = north (so +Z = south).
/// - Origin = the route file's `origin` (lat/lon) projected to (0, 0, 0). Each section file has its own
///   origin; sections that chain into a full-route run carry `originOffset` so they line up.
/// - Yaw (heading) in radians about +Y, right-hand rule: 0 faces north (-Z), +π/2 faces west (-X).
///   Forward vector = (-sin yaw, 0, -cos yaw). GameWorld builds `simd_quatf(angle: Float(yaw), axis: [0,1,0])`.
/// - Simulation uses `Double` for determinism headroom; GameWorld converts to `Float` only for rendering.
public typealias Vec3 = SIMD3<Double>
public typealias Vec2 = SIMD2<Double>

/// Latitude/longitude in WGS84 degrees. Only the map pipeline and route-file metadata use it;
/// gameplay works in local metres.
public struct GeoPoint: Hashable, Codable, Sendable {
    public var lat: Double
    public var lon: Double
    public init(lat: Double, lon: Double) { self.lat = lat; self.lon = lon }
}

/// A position and heading in the world.
public struct Pose: Hashable, Codable, Sendable {
    public var position: Vec3
    /// Radians, see the yaw convention above.
    public var yaw: Double
    public init(position: Vec3, yaw: Double) { self.position = position; self.yaw = yaw }
}

/// Plan-view (XZ) helpers used by every module. Kept here so everyone agrees on the conventions.
public enum Plan {
    /// Drops Y: (x, y, z) -> (x, z).
    @inlinable public static func xz(_ p: Vec3) -> Vec2 { Vec2(p.x, p.z) }
}
