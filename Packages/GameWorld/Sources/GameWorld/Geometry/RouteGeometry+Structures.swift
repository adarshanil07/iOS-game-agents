// Owner: gameplay-engineer. Walls, portals and piers from the format 2 structure data (T-100).
import CoreContracts
import simd

extension RouteGeometry {
    /// Slab thickness the data gives each road a deck carries; roads without one keep the M1 slab.
    static func deckThicknesses(_ route: RouteSectionData) -> [RoadID: Double] {
        var out: [RoadID: Double] = [:]
        for deck in route.structures.decks { for id in deck.roads { out[id] = max(out[id] ?? 0, deck.thicknessMetres) } }
        return out
    }

    mutating func addStructures(_ route: RouteSectionData) {
        for pier in route.structures.piers where pier.heightMetres > 0.2 {
            sink.box(.concrete, base: pier.base, size: Vec3(max(pier.size.x, 0.3), pier.heightMetres, max(pier.size.y, 0.3)), yaw: pier.yaw)
            counts.piers += 1
        }
        for wall in route.structures.walls where wall.line.count >= 2 { addWall(wall) }
        for portal in route.structures.portals { addPortal(portal) }
    }

    /// A vertical wall seen from both sides, with a coping strip on top.
    private mutating func addWall(_ wall: StructureData.Wall) {
        let up = Vec3(0, wall.heightMetres, 0)
        for i in 0..<(wall.line.count - 1) {
            let a = wall.line[i], b = wall.line[i + 1]
            let d = Vec2(b.x - a.x, b.z - a.z)
            guard simd_length(d) > 0.05 else { continue }
            let u = simd_normalize(d), side = Vec3(-u.y, 0, u.x)
            sink.quad(.concrete, a, b, b + up, a + up, facing: side)
            sink.quad(.concrete, a, b, b + up, a + up, facing: -side)
            sink.quad(.concrete, a + up - side * 0.15, b + up - side * 0.15, b + up + side * 0.15, a + up + side * 0.15, facing: Self.up)
        }
    }

    /// Two jambs and a lintel round the mouth. `pose.yaw` follows the road convention: local +z runs along travel.
    private mutating func addPortal(_ p: StructureData.Portal) {
        let yaw = p.pose.yaw, base = p.pose.position
        let across = Vec3(cos(yaw), 0, -sin(yaw))
        let depth = 0.8, jamb = 0.7
        for s in [-1.0, 1.0] {
            sink.box(.concrete, base: base + across * s * (p.widthMetres / 2 + jamb / 2), size: Vec3(jamb, p.heightMetres + 1.0, depth), yaw: yaw)
        }
        sink.box(.concrete, base: base + Vec3(0, p.heightMetres, 0), size: Vec3(p.widthMetres + jamb * 2, 1.0, depth), yaw: yaw)
    }
}
