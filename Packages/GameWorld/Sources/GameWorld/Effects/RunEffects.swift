// Owner: gameplay-engineer. Speed lines and the camera flash: children of the camera, allocation-free per frame.
import RealityKit
import simd

/// Streaks that rush past the camera above `startFraction` of top speed. Off under Reduce Motion.
@MainActor
final class SpeedLines {
    let root = Entity()
    private var lines: [Entity] = []
    private var angles: [Float] = []
    private var radii: [Float] = []
    private var depths: [Float] = []
    private var intensity: Float = -1

    static let count = 28
    static let nearMetres: Float = 1.0
    static let farMetres: Float = 28
    static let startFraction: Float = 0.6

    init() {
        let mesh = MeshResource.generateBox(size: [0.012, 0.012, 1.6])
        var material = UnlitMaterial(color: .white)
        material.blending = .transparent(opacity: .init(floatLiteral: 0.55))
        for i in 0..<Self.count {
            let line = ModelEntity(mesh: mesh, materials: [material])
            lines.append(line)
            // Deterministic scatter in a ring around the view axis, outside the car's silhouette.
            let u = Float(i) / Float(Self.count)
            angles.append(u * 2 * .pi * 3.0)
            radii.append(0.9 + 1.3 * Float((i * 7) % 11) / 10)
            depths.append(-(Self.nearMetres + (Self.farMetres - Self.nearMetres) * Float((i * 5) % Self.count) / Float(Self.count)))
            root.addChild(line)
        }
        root.components.set(OpacityComponent(opacity: 0))
        root.isEnabled = false
    }

    /// - Parameters:
    ///   - speedFraction: speed over top speed.
    ///   - metresPerSecond: car speed, so streaks keep pace with the road.
    func update(dt: Float, speedFraction: Float, boosting: Bool, metresPerSecond: Float, reduceMotion: Bool) {
        let target: Float = reduceMotion ? 0 : (boosting ? 1 : min(max((speedFraction - Self.startFraction) / (1 - Self.startFraction), 0), 1))
        if target != intensity {
            intensity = target
            root.isEnabled = target > 0.01
            root.components.set(OpacityComponent(opacity: target * 0.7))
        }
        guard root.isEnabled else { return }
        let travel = metresPerSecond * dt
        for i in 0..<lines.count {
            var z = depths[i] + travel
            if z > -Self.nearMetres { z -= (Self.farMetres - Self.nearMetres) }
            depths[i] = z
            let a = angles[i], r = radii[i]
            lines[i].position = SIMD3<Float>(cos(a) * r * 1.5, sin(a) * r * 0.8, z)
        }
    }
}

/// Full-screen white flash for a speed-camera hit. Reduce Motion: a soft, long, dim wash instead of a strobe.
@MainActor
final class CameraFlash {
    let entity: ModelEntity
    private var remaining: Float = 0
    private var duration: Float = 1
    private var peak: Float = 0
    private var lastOpacity: Float = -1

    static let peakOpacity: Float = 0.85
    static let seconds: Float = 0.28
    static let reducedPeakOpacity: Float = 0.2
    static let reducedSeconds: Float = 0.7

    init() {
        var material = UnlitMaterial(color: .white)
        material.blending = .transparent(opacity: .init(floatLiteral: 1))
        entity = ModelEntity(mesh: .generatePlane(width: 5, height: 5), materials: [material])
        entity.position = [0, 0, -0.6]
        entity.components.set(OpacityComponent(opacity: 0))
        entity.isEnabled = false
    }

    func trigger(reduceMotion: Bool) {
        peak = reduceMotion ? Self.reducedPeakOpacity : Self.peakOpacity
        duration = reduceMotion ? Self.reducedSeconds : Self.seconds
        remaining = duration
    }

    func reset() { remaining = 0; entity.isEnabled = false; lastOpacity = -1 }

    func update(dt: Float) {
        guard remaining > 0 else { return }
        remaining = max(remaining - dt, 0)
        let opacity = peak * (remaining / duration)
        if remaining == 0 { entity.isEnabled = false; lastOpacity = -1; return }
        entity.isEnabled = true
        if abs(opacity - lastOpacity) > 0.01 {
            lastOpacity = opacity
            entity.components.set(OpacityComponent(opacity: opacity))
        }
    }
}
