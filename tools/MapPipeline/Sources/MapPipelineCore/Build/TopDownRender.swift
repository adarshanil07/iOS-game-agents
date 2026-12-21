// Owner: map-data task (gameplay-engineer). T-097: top-down PNG of a built route file for review: roads, junction
// polygons, edge bands coloured, structures, markings. Plan view, north up (x east, -z north).
import CoreContracts
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum TopDownRender {
    public struct View: Sendable {
        public var centre: Vec2
        public var halfWidthMetres: Double
        public var halfHeightMetres: Double
        public var pixelsPerMetre: Double
        public init(centre: Vec2, halfWidthMetres: Double, halfHeightMetres: Double, pixelsPerMetre: Double) {
            self.centre = centre; self.halfWidthMetres = halfWidthMetres; self.halfHeightMetres = halfHeightMetres; self.pixelsPerMetre = pixelsPerMetre
        }
        public static func whole(_ route: RouteSectionData, pixelsPerMetre: Double) -> View {
            let b = route.bounds
            return View(centre: Vec2((b.min.x + b.max.x) / 2, (b.min.y + b.max.y) / 2), halfWidthMetres: (b.max.x - b.min.x) / 2,
                        halfHeightMetres: (b.max.y - b.min.y) / 2, pixelsPerMetre: pixelsPerMetre)
        }
    }

    static func rgb(_ r: Double, _ g: Double, _ b: Double, _ a: Double = 1) -> CGColor { CGColor(srgbRed: r, green: g, blue: b, alpha: a) }

    public static func png(route: RouteSectionData, view: View) throws -> Data {
        let w = Int(view.halfWidthMetres * 2 * view.pixelsPerMetre), h = Int(view.halfHeightMetres * 2 * view.pixelsPerMetre)
        guard w > 0, h > 0, w * h < 60_000_000,
              let ctx = CGContext(data: nil, width: w, height: h, bitsPerComponent: 8, bytesPerRow: 0,
                                  space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
        else { throw PipelineError.build("render size \(w)x\(h) is not valid") }
        let k = view.pixelsPerMetre
        func pt(_ x: Double, _ z: Double) -> CGPoint {
            CGPoint(x: (x - view.centre.x) * k + Double(w) / 2, y: Double(h) / 2 - (z - view.centre.y) * k)
        }
        ctx.setFillColor(rgb(0.80, 0.86, 0.72)); ctx.fill(CGRect(x: 0, y: 0, width: w, height: h))
        ctx.setLineCap(.butt); ctx.setLineJoin(.round)
        func stroke(_ pts: [Vec3], width: Double, color: CGColor, dashed: Bool = false) {
            guard pts.count >= 2 else { return }
            ctx.setStrokeColor(color); ctx.setLineWidth(max(width * k, 0.6))
            ctx.setLineDash(phase: 0, lengths: dashed ? [4, 3] : [])
            ctx.beginPath(); ctx.move(to: pt(pts[0].x, pts[0].z))
            for p in pts.dropFirst() { ctx.addLine(to: pt(p.x, p.z)) }
            ctx.strokePath()
        }
        func fill(_ pts: [Vec2], color: CGColor) {
            guard pts.count >= 3 else { return }
            ctx.setFillColor(color); ctx.beginPath(); ctx.move(to: pt(pts[0].x, pts[0].y))
            for p in pts.dropFirst() { ctx.addLine(to: pt(p.x, p.y)) }
            ctx.closePath(); ctx.fillPath()
        }
        // Order: scenery, ground roads, then raised roads on top.
        let order = route.roads.sorted { (a, b) in
            let ka = (a.role == .scenery ? 0 : 1, a.centreline.map(\.y).max() ?? 0), kb = (b.role == .scenery ? 0 : 1, b.centreline.map(\.y).max() ?? 0)
            return ka < kb
        }
        for r in order {
            let hw = r.lanes.reduce(0) { $0 + $1.widthMetres } / 2
            // Edge bands, outermost first so inner bands draw over them.
            if let e = r.edges {
                for (side, sign) in [(e.left, -1.0), (e.right, 1.0)] {
                    var offset = hw
                    var spans: [(EdgeBand, Double, Double)] = []
                    for b in side.bands { spans.append((b, offset, offset + b.widthMetres)); offset += b.widthMetres }
                    for (b, a, z) in spans.reversed() {
                        let mid = sign * (a + z) / 2
                        let col: CGColor
                        switch b.kind {
                        case .hardShoulder, .strip: col = rgb(0.62, 0.62, 0.64)
                        case .kerb: col = rgb(1, 1, 1)
                        case .footway: col = rgb(0.86, 0.78, 0.62)
                        case .verge: col = rgb(0.45, 0.70, 0.35)
                        case .gravel: col = rgb(0.70, 0.64, 0.55)
                        }
                        stroke(offsetPolyline(r.centreline, by: mid), width: z - a, color: col)
                    }
                    if let bar = side.barrier {
                        let col = bar.kind == .parapet ? rgb(0.45, 0.2, 0.7) : bar.kind == .wall ? rgb(0.2, 0.2, 0.2) : rgb(0.85, 0.1, 0.1)
                        stroke(offsetPolyline(r.centreline, by: sign * (hw + bar.offsetMetres)), width: 0.6, color: col)
                    }
                }
            }
            let asphalt: CGColor = r.role == .scenery ? rgb(0.52, 0.52, 0.55) : r.role == .route ? rgb(0.25, 0.27, 0.32)
                : r.role == .opposing ? rgb(0.33, 0.35, 0.40) : r.role == .junction ? rgb(0.30, 0.32, 0.36) : rgb(0.42, 0.44, 0.48)
            stroke(r.centreline, width: hw * 2, color: asphalt)
            if r.structure == .underpass || r.structure == .tunnel { stroke(r.centreline, width: hw * 2, color: rgb(0.15, 0.45, 0.80, 0.55)) }
            if r.structure == .bridge { stroke(r.centreline, width: hw * 2, color: rgb(0.75, 0.50, 0.15, 0.40)) }
        }
        for j in route.junctions {
            guard let s = j.surface else { continue }
            fill(s.outline.map { Plan.xz($0) }, color: rgb(1.0, 0.55, 0.10, 0.75))
            for i in s.islands { fill(i.outline.map { Plan.xz($0) }, color: rgb(0.35, 0.75, 0.30)) }
        }
        for b in route.barriers { stroke(b.line, width: 0.8, color: rgb(0.9, 0.05, 0.05)) }
        for d in route.structures.decks {
            ctx.setStrokeColor(rgb(0.55, 0.15, 0.75)); ctx.setLineWidth(1.2); ctx.setLineDash(phase: 0, lengths: [])
            ctx.beginPath(); ctx.move(to: pt(d.outline[0].x, d.outline[0].y))
            for p in d.outline.dropFirst() { ctx.addLine(to: pt(p.x, p.y)) }
            ctx.closePath(); ctx.strokePath()
        }
        for p in route.structures.piers {
            ctx.setFillColor(rgb(0.1, 0.1, 0.1)); let c = pt(p.base.x, p.base.z)
            ctx.fill(CGRect(x: c.x - 1.5, y: c.y - 1.5, width: 3, height: 3))
        }
        for wall in route.structures.walls { stroke(wall.line, width: 0.8, color: rgb(0.0, 0.0, 0.0)) }
        for m in route.markings {
            let col: CGColor = m.kind == .chevrons ? rgb(1, 0.95, 0.2) : m.kind == .arrow ? rgb(1, 1, 1) : rgb(0.9, 0.2, 0.9)
            fill(m.outline.map { Plan.xz($0) }, color: col)
        }
        stroke(route.roads.first { $0.id == route.routePath.roads.first }.map { _ in routeLine(route) } ?? [], width: 1.2, color: rgb(1, 0.1, 0.1), dashed: true)
        guard let image = ctx.makeImage() else { throw PipelineError.build("render failed") }
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil) else { throw PipelineError.build("png encoder missing") }
        CGImageDestinationAddImage(dest, image, nil)
        guard CGImageDestinationFinalize(dest) else { throw PipelineError.build("png encode failed") }
        return data as Data
    }

    static func routeLine(_ route: RouteSectionData) -> [Vec3] {
        let byID = Dictionary(uniqueKeysWithValues: route.roads.map { ($0.id, $0) })
        return route.routePath.roads.flatMap { byID[$0]?.centreline ?? [] }
    }
}
