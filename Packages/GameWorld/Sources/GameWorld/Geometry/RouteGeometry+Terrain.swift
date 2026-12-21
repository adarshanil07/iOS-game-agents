// Owner: gameplay-engineer. Ground heights from the format 2 terrain grid (T-100).
import CoreContracts
import simd

extension RouteGeometry {
    /// Ground cells per tile side where the terrain has slopes in the tile (about 12.5 m, the grid's 12 m).
    static let terrainGroundGrid = 64
    static let flatTolerance = 0.05

    /// True if any terrain sample inside (or on the edge of) the tile is off flat.
    static func isSloped(_ terrain: TerrainData?, tile key: TileKey) -> Bool {
        guard let t = terrain else { return false }
        let o = TileSink.origin(of: key), half = TileSink.tileSize / 2
        let c0 = max(Int(((o.x - half - t.origin.x) / t.cellMetres).rounded(.down)), 0)
        let c1 = min(Int(((o.x + half - t.origin.x) / t.cellMetres).rounded(.up)), t.columns - 1)
        let r0 = max(Int(((o.z - half - t.origin.y) / t.cellMetres).rounded(.down)), 0)
        let r1 = min(Int(((o.z + half - t.origin.y) / t.cellMetres).rounded(.up)), t.rows - 1)
        guard c0 <= c1, r0 <= r1 else { return false }
        for r in r0...r1 { for c in c0...c1 where abs(t.heights[r * t.columns + c]) > flatTolerance { return true } }
        return false
    }
}
