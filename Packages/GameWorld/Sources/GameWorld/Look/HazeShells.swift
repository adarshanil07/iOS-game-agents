// Owner: gameplay-engineer. Distance haze as nested translucent shells around the camera (T-107).
//
// Why shells: the planned surface shader needs a Metal compile, and this build machine has no Metal Toolchain
// (`xcrun metal` fails), so a CustomMaterial haze would break the gate. Each shell is an open cylinder with the haze
// colour, opaque near the ground and fading out with height. Objects behind a shell are tinted; objects in front are
// not (depth test), and all shells share one colour so draw order does not matter. Three shells at 300, 480 and 690 m
// give about 25 percent haze at 300 m and 95 percent beyond 700 m.
import CoreGraphics
import Foundation
import RealityKit
import simd

struct HazeFollowComponent: Component {
    weak var target: Entity?
}

/// Keeps each shell centred on the camera: one position write per shell per frame, no allocation.
@MainActor
struct HazeFollowSystem: System {
    static let query = EntityQuery(where: .has(HazeFollowComponent.self))
    static var registered = false

    init(scene: Scene) {}

    func update(context: SceneUpdateContext) {
        for entity in context.entities(matching: Self.query, updatingSystemWhen: .rendering) {
            Self.follow(entity)
        }
    }

    /// Moves the shell to the camera's x and z at ground level.
    static func follow(_ entity: Entity) {
        guard let target = entity.components[HazeFollowComponent.self]?.target else { return }
        let p = target.position(relativeTo: nil)
        entity.setPosition([p.x, 0, p.z], relativeTo: nil)
    }
}

@MainActor
enum HazeShells {
    struct Shell: Equatable {
        var radius: Float
        var opacity: Float
    }

    /// Radii and opacities derived from `LookTuning`: fog is 0 at start, `fullFraction` at the full distance.
    static func shells(_ look: LookTuning) -> [Shell] {
        let start = look.hazeStartMetres, full = look.hazeFullMetres
        let radii = [start + 0.1 * (full - start), start + 0.5 * (full - start), full - 0.02 * (full - start)]
        // Cumulative target coverage at each radius (fraction of the way to full haze).
        let coverage: [Float] = [0.25, 0.62, 0.95]
        var previous: Float = 0
        return zip(radii, coverage).map { radius, c in
            // Solve 1 - (1 - previous)(1 - a) = c for a.
            let a = (c - previous) / (1 - previous)
            previous = c
            return Shell(radius: radius, opacity: a)
        }
    }

    static func register() {
        guard !HazeFollowSystem.registered else { return }
        HazeFollowSystem.registered = true
        HazeFollowComponent.registerComponent()
        HazeFollowSystem.registerSystem()
    }

    /// One entity holding every shell; add it to the scene root.
    static func make(look: LookTuning, follow camera: Entity) -> Entity {
        register()
        let holder = Entity()
        holder.name = "lookHaze"
        guard let fade = fadeTexture(), let mesh = try? cylinder(segments: 40, bottom: -30, top: 170) else { return holder }
        for shell in shells(look) {
            var material = UnlitMaterial(color: .init(red: CGFloat(look.skyHorizon.x), green: CGFloat(look.skyHorizon.y),
                                                      blue: CGFloat(look.skyHorizon.z), alpha: 1))
            material.blending = .transparent(opacity: .init(scale: shell.opacity, texture: .init(fade)))
            material.faceCulling = .front // camera is inside every shell: draw the far wall only, half the fill cost of .none
            let model = ModelEntity(mesh: mesh, materials: [material])
            model.name = "hazeShell"
            model.scale = [shell.radius, 1, shell.radius]
            model.components.set(HazeFollowComponent(target: camera))
            holder.addChild(model)
        }
        return holder
    }

    /// Unit-radius open cylinder; v = 0 at the bottom, 1 at the top.
    static func cylinder(segments: Int, bottom: Float, top: Float) throws -> MeshResource {
        var positions: [SIMD3<Float>] = [], uvs: [SIMD2<Float>] = [], indices: [UInt32] = []
        for i in 0...segments {
            let a = Float(i) / Float(segments) * 2 * .pi
            positions.append([cos(a), bottom, sin(a)]); uvs.append([Float(i) / Float(segments), 0])
            positions.append([cos(a), top, sin(a)]); uvs.append([Float(i) / Float(segments), 1])
        }
        for i in 0..<segments {
            let b = UInt32(i * 2)
            indices += [b, b + 1, b + 2, b + 1, b + 3, b + 2]
        }
        var d = MeshDescriptor(name: "hazeCylinder")
        d.positions = MeshBuffers.Positions(positions)
        d.textureCoordinates = MeshBuffers.TextureCoordinates(uvs)
        d.primitives = .triangles(indices)
        return try MeshResource.generate(from: [d])
    }

    /// Opacity by height (single channel): 1 up to 4 m above ground, easing to 0 at 140 m. Row 0 is the top (v = 1 flipped).
    static func fadeBytes(rows: Int = 64) -> [UInt8] {
        let bottom: Float = -30, top: Float = 170
        var bytes = [UInt8](repeating: 0, count: rows)
        for r in 0..<rows {
            let y = top - (Float(r) + 0.5) / Float(rows) * (top - bottom)
            let t = max(0, min(1, (y - 4) / 136))
            let s = 1 - t * t * (3 - 2 * t)
            bytes[r] = UInt8((s * 255).rounded())
        }
        return bytes
    }

    static func fadeTexture() -> TextureResource? {
        let rows = 64
        let bytes = fadeBytes(rows: rows)
        guard let provider = CGDataProvider(data: Data(bytes) as CFData),
              let image = CGImage(width: 1, height: rows, bitsPerComponent: 8, bitsPerPixel: 8, bytesPerRow: 1,
                                  space: CGColorSpaceCreateDeviceGray(), bitmapInfo: CGBitmapInfo(rawValue: 0),
                                  provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent)
        else { return nil }
        return try? TextureResource(image: image, withName: nil, options: .init(semantic: .scalar))
    }
}
