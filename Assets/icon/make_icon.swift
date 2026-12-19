// Regenerates App/Assets.xcassets/AppIcon.appiconset/AppIcon.png (1024x1024 sRGB, opaque).
// Usage: swift Assets/icon/make_icon.swift <output.png>
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

let S = 1024
guard CommandLine.arguments.count > 1 else { fatalError("usage: make_icon.swift out.png") }
let cs = CGColorSpace(name: CGColorSpace.sRGB)!
guard let c = CGContext(data: nil, width: S, height: S, bitsPerComponent: 8, bytesPerRow: 0, space: cs,
                        bitmapInfo: CGImageAlphaInfo.noneSkipLast.rawValue) else { fatalError("ctx") }
c.translateBy(x: 0, y: CGFloat(S)); c.scaleBy(x: 1, y: -1) // top-left origin
func col(_ r: Int, _ g: Int, _ b: Int) -> CGColor { CGColor(colorSpace: cs, components: [CGFloat(r)/255, CGFloat(g)/255, CGFloat(b)/255, 1])! }
func poly(_ pts: [(CGFloat, CGFloat)], _ color: CGColor) {
    c.setFillColor(color); c.beginPath(); c.move(to: CGPoint(x: pts[0].0, y: pts[0].1))
    for p in pts.dropFirst() { c.addLine(to: CGPoint(x: p.0, y: p.1)) }
    c.closePath(); c.fillPath()
}
func rrect(_ r: CGRect, _ rad: CGFloat, _ color: CGColor) {
    c.setFillColor(color); c.addPath(CGPath(roundedRect: r, cornerWidth: rad, cornerHeight: rad, transform: nil)); c.fillPath()
}
// Sky gradient
let g = CGGradient(colorsSpace: cs, colors: [col(28, 40, 92), col(236, 120, 80), col(255, 196, 110)] as CFArray, locations: [0, 0.7, 1])!
c.drawLinearGradient(g, start: CGPoint(x: 0, y: 0), end: CGPoint(x: 0, y: 470), options: [])
c.setFillColor(col(255, 196, 110)); c.fill(CGRect(x: 0, y: 470, width: 1024, height: 554))
// Skyline of plain blocks (far, lighter; near, darker)
let far: [(CGFloat, CGFloat, CGFloat)] = [(60,90,320),(180,70,350),(270,110,300),(600,80,330),(690,100,360),(800,90,310),(900,140,340)]
for b in far { c.setFillColor(col(120, 84, 120)); c.fill(CGRect(x: b.0, y: b.2, width: b.1, height: 480 - b.2)) }
let near: [(CGFloat, CGFloat, CGFloat)] = [(0,130,380),(120,90,410),(200,120,360),(330,70,430),(630,90,400),(710,110,340),(830,80,420),(900,130,375)]
for b in near { c.setFillColor(col(66, 56, 100)); c.fill(CGRect(x: b.0, y: b.2, width: b.1, height: 480 - b.2)) }
// Ground
c.setFillColor(col(30, 74, 84)); c.fill(CGRect(x: 0, y: 470, width: 1024, height: 554))
// Road: curves slightly right toward the vanishing point
let vx: CGFloat = 600, vy: CGFloat = 470
poly([(vx - 14, vy), (vx + 14, vy), (1000, 1024), (24, 1024)], col(38, 40, 52))
// Kerb edges
poly([(vx - 14, vy), (vx - 8, vy), (-40, 1024), (24, 1024)], col(200, 200, 205))
poly([(vx + 8, vy), (vx + 14, vy), (1000, 1024), (1064, 1024)], col(200, 200, 205))
// Lane dashes (perspective): t is 0 at the horizon, 1 at the bottom edge
let bands: [(CGFloat, CGFloat)] = [(0.04, 0.09), (0.16, 0.26), (0.36, 0.52), (0.62, 0.80)]
for (a, b) in bands {
    func pt(_ t: CGFloat, _ side: CGFloat) -> (CGFloat, CGFloat) {
        (vx + (512 - vx) * t + side * (1.5 + 24 * t), vy + (1024 - vy) * t)
    }
    poly([pt(a, -1), pt(a, 1), pt(b, 1), pt(b, -1)], col(250, 250, 245))
}
// Car (rear view)
c.saveGState(); c.translateBy(x: 512, y: 905); c.scaleBy(x: 0.78, y: 0.78); c.translateBy(x: -512, y: -905)
let cx: CGFloat = 512
c.setFillColor(col(20, 22, 34)); c.setAlpha(0.45); c.fillEllipse(in: CGRect(x: cx - 300, y: 850, width: 600, height: 70)); c.setAlpha(1)
rrect(CGRect(x: cx - 140, y: 560, width: 280, height: 180), 40, col(44, 58, 84))       // cabin
rrect(CGRect(x: cx - 112, y: 580, width: 224, height: 110), 24, col(110, 140, 170))   // rear window
rrect(CGRect(x: cx - 300, y: 680, width: 600, height: 200), 60, col(255, 200, 40))     // body
rrect(CGRect(x: cx - 300, y: 800, width: 600, height: 80), 36, col(226, 160, 20))      // lower shade
rrect(CGRect(x: cx - 250, y: 730, width: 130, height: 56), 14, col(214, 40, 48))       // tail lights
rrect(CGRect(x: cx + 120, y: 730, width: 130, height: 56), 14, col(214, 40, 48))
rrect(CGRect(x: cx - 70, y: 810, width: 140, height: 40), 8, col(60, 64, 80))          // plain plate-shaped panel, blank
rrect(CGRect(x: cx - 330, y: 840, width: 90, height: 70), 22, col(18, 18, 24))         // wheels
rrect(CGRect(x: cx + 240, y: 840, width: 90, height: 70), 22, col(18, 18, 24))
c.restoreGState()
// Write
let url = URL(fileURLWithPath: CommandLine.arguments[1]) as CFURL
guard let img = c.makeImage(), let d = CGImageDestinationCreateWithURL(url, UTType.png.identifier as CFString, 1, nil) else { fatalError("encode") }
CGImageDestinationAddImage(d, img, nil)
guard CGImageDestinationFinalize(d) else { fatalError("write") }
