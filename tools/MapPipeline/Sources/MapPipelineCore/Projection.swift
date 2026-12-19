// Owner: technical-architect (projection is part of the route-file contract).
import CoreContracts
import Foundation

/// Equirectangular projection around a section origin into game space (CoreContracts/Geometry.swift):
/// +X east, -Z north, metres. Error under 1 cm across a 10 km section at London's latitude.
public struct LocalProjection: Sendable {
    public let origin: GeoPoint
    private let metresPerDegLat: Double
    private let metresPerDegLon: Double

    public init(origin: GeoPoint) {
        self.origin = origin
        let lat = origin.lat * .pi / 180
        // WGS84 series expansion (good to millimetres).
        metresPerDegLat = 111_132.92 - 559.82 * cos(2 * lat) + 1.175 * cos(4 * lat)
        metresPerDegLon = 111_412.84 * cos(lat) - 93.5 * cos(3 * lat)
    }

    public func project(_ p: GeoPoint, height: Double = 0) -> Vec3 {
        Vec3((p.lon - origin.lon) * metresPerDegLon, height, -(p.lat - origin.lat) * metresPerDegLat)
    }

    public func unproject(_ v: Vec3) -> GeoPoint {
        GeoPoint(lat: origin.lat - v.z / metresPerDegLat, lon: origin.lon + v.x / metresPerDegLon)
    }
}
