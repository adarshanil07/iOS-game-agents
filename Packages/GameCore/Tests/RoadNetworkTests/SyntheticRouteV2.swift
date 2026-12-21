// Owner: gameplay-engineer (T-098). The synthetic section with format 2 data, for exact assertions.
import CoreContracts

extension SyntheticRoute {
    static let kerbHeight = 0.12

    /// `section()` plus: road A with edges (left: edge line + 2 m verge; right: edge line, 2.5 m hard shoulder, 0.15 m kerb 0.12 m
    /// high, 3 m verge, steel barrier 8 m outside the lanes), a junction polygon (x 100...140, z -300...-260) with a raised and a painted
    /// island, a free barrier line and a tunnel wall. Road A runs along -z, so right of travel is +x; its lanes span x -5.475...5.475.
    static func sectionV2() -> RouteSectionData {
        var s = section()
        let left = EdgeSide(edgeLine: true, bands: [EdgeBand(kind: .verge, widthMetres: 2)!], barrier: nil)
        let right = EdgeSide(edgeLine: true, bands: [EdgeBand(kind: .hardShoulder, widthMetres: 2.5)!,
                                                      EdgeBand(kind: .kerb, widthMetres: 0.15, heightMetres: kerbHeight)!,
                                                      EdgeBand(kind: .verge, widthMetres: 3)!],
                             barrier: BarrierPlacement(kind: .steelBeam, offsetMetres: 8, heightMetres: 0.8))
        s.roads[0].edges = EdgeProfile(left: left, right: right)
        let outline = [Vec3(100, 0, -300), Vec3(140, 0, -300), Vec3(140, 0, -260), Vec3(100, 0, -260)]
        let raised = JunctionSurface.Island(outline: [Vec3(110, 0, -290), Vec3(110, 0, -280), Vec3(120, 0, -280), Vec3(120, 0, -290)], raised: true)
        let painted = JunctionSurface.Island(outline: [Vec3(125, 0, -290), Vec3(125, 0, -280), Vec3(135, 0, -280), Vec3(135, 0, -290)], raised: false)
        s.junctions.append(JunctionData(id: "jn2", kind: .roundabout, position: Vec3(120, 0, -280), links: [], signal: nil,
                                        surface: JunctionSurface(outline: outline, islands: [raised, painted], kerbHeightMetres: kerbHeight)))
        s.barriers = [BarrierData(kind: .concreteStep, line: [Vec3(300, 0, -100), Vec3(300, 0, -200)], heightMetres: 0.8, source: [])]
        s.structures = StructureData(walls: [.init(kind: .tunnel, line: [Vec3(400, 0, -100), Vec3(450, 0, -100)], heightMetres: 5)])
        return s
    }
}
