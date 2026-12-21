// Owner: gameplay-engineer. Moves a section into the first section's coordinates (originOffset).
import CoreContracts

extension RouteSectionData {
    /// The section with every position the road graph uses moved by `originOffset`. Identity when zero.
    func shiftedToRouteOrigin() -> RouteSectionData {
        let o = originOffset
        if o == .zero { return self }
        let o2 = Vec2(o.x, o.z)
        func line(_ l: LineSegment) -> LineSegment { LineSegment(a: l.a + o, b: l.b + o) }
        var s = self
        for i in s.roads.indices { s.roads[i].centreline = s.roads[i].centreline.map { $0 + o } }
        for i in s.junctions.indices { s.junctions[i].position += o }
        s.routePath.start.position += o
        s.routePath.startLine = line(s.routePath.startLine); s.routePath.finishLine = line(s.routePath.finishLine)
        for i in s.signals.indices {
            for k in s.signals[i].stopLines.indices { s.signals[i].stopLines[k].line = line(s.signals[i].stopLines[k].line) }
        }
        for i in s.cameras.indices {
            s.cameras[i].position += o; s.cameras[i].triggerLine = line(s.cameras[i].triggerLine)
            s.cameras[i].exitLine = s.cameras[i].exitLine.map(line)
        }
        for i in s.buildings.indices { s.buildings[i].footprint = s.buildings[i].footprint.map { $0 + o2 } }
        for i in s.coverZones.indices { s.coverZones[i].outline = s.coverZones[i].outline.map { $0 + o2 } }
        for i in s.junctions.indices {
            guard let surface = s.junctions[i].surface else { continue }
            let islands = surface.islands.map { JunctionSurface.Island(outline: $0.outline.map { $0 + o }, raised: $0.raised) }
            s.junctions[i].surface = JunctionSurface(outline: surface.outline.map { $0 + o }, islands: islands,
                                                     kerbHeightMetres: surface.kerbHeightMetres) ?? surface
        }
        for i in s.barriers.indices { s.barriers[i].line = s.barriers[i].line.map { $0 + o } }
        for i in s.structures.walls.indices { s.structures.walls[i].line = s.structures.walls[i].line.map { $0 + o } }
        return s
    }
}
