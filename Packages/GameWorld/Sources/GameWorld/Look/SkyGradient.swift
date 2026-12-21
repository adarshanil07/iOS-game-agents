// Owner: gameplay-engineer. Procedural sky: the visible dome and the fallback image-based light (T-107).
import Foundation
import CoreGraphics
import RealityKit
import simd

enum SkyGradient {
    /// Colour (sRGB, 0...1) at `elevation` in -1...1 (-1 straight down, 0 horizon, 1 zenith).
    static func colour(elevation: Float, _ look: LookTuning) -> SIMD3<Float> {
        if elevation <= 0 {
            // Below the horizon: haze fading into the ground bounce, so the dome never shows a hard seam.
            let t = min(1, -elevation * 3)
            return simd_mix(look.skyHorizon, look.groundBounce, SIMD3(repeating: t))
        }
        // Quick rise out of the haze near the horizon, then a slow climb to the zenith blue.
        let t = pow(elevation, 0.55)
        return simd_mix(look.skyHorizon, look.skyZenith, SIMD3(repeating: t))
    }

    /// `rows` pixels tall, top row = zenith, bottom row = nadir.
    static func verticalImage(width: Int, rows: Int, _ look: LookTuning) -> CGImage? {
        image(width: width, height: rows) { _, y in
            colour(elevation: 1 - 2 * (Float(y) + 0.5) / Float(rows), look)
        }
    }

    /// Equirectangular image (2:1) for the fallback image-based light, with a soft warm patch toward the sun.
    static func equirectangular(width: Int, _ look: LookTuning) -> CGImage? {
        let height = width / 2
        let sun = look.towardSun
        return image(width: width, height: height) { x, y in
            let lon = (Float(x) + 0.5) / Float(width) * 2 * .pi - .pi
            let lat = (0.5 - (Float(y) + 0.5) / Float(height)) * .pi
            var c = colour(elevation: sin(lat), look)
            let dir = SIMD3<Float>(cos(lat) * sin(lon), sin(lat), -cos(lat) * cos(lon))
            let glow = pow(max(0, simd_dot(dir, sun)), 24) * 0.35
            c += look.sunColour * glow
            return simd_clamp(c, .zero, .one)
        }
    }

    private static func image(width: Int, height: Int, _ pixel: (Int, Int) -> SIMD3<Float>) -> CGImage? {
        var bytes = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            for x in 0..<width {
                let c = pixel(x, y)
                let i = (y * width + x) * 4
                bytes[i] = UInt8((c.x * 255).rounded()); bytes[i + 1] = UInt8((c.y * 255).rounded()); bytes[i + 2] = UInt8((c.z * 255).rounded())
            }
        }
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(width: width, height: height, bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: width * 4,
                       space: CGColorSpace(name: CGColorSpace.sRGB)!,
                       bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue),
                       provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
    }
}
