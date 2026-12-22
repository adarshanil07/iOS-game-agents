// Owner: performance-engineer (T-136). What each RenderQuality tier changes in the scene.
import Foundation
import RealityKit

/// Render cost knobs derived from a `RenderQuality`. Pure values (tested); `apply(to:)` pushes them into the scene.
struct QualitySettings: Equatable {
    var shadowsOn: Bool
    var shadowDistanceMetres: Float
    var hazeOn: Bool
    var propRadiusScale: Float

    init(_ quality: RenderQuality, look: LookTuning = .london) {
        shadowsOn = quality.shadowsEnabled
        switch quality.tier {
        case .high:
            shadowDistanceMetres = look.shadowDistanceMetres
            hazeOn = true
            propRadiusScale = 1
        case .low:
            shadowDistanceMetres = look.shadowDistanceMetres * 0.35   // 21 m: shadows only near the car
            hazeOn = false                                            // three full-screen translucent passes
            propRadiusScale = 0.6
        }
    }

    /// Finds the sun and haze by name under `root`. Missing ones are skipped (they may not be attached yet).
    @MainActor
    func apply(to root: Entity, look: LookTuning = .london) {
        if let sun = root.children.first(where: { $0.name == "lookSun" }) {
            if shadowsOn {
                sun.components.set(DirectionalLightComponent.Shadow(
                    shadowProjection: .automatic(maximumDistance: shadowDistanceMetres), depthBias: look.shadowDepthBias))
            } else {
                sun.components.remove(DirectionalLightComponent.Shadow.self)
            }
        }
        root.children.first(where: { $0.name == "lookHaze" })?.isEnabled = hazeOn
    }
}
