import Testing
import RealityKit
@testable import GameWorld

@MainActor
struct QualityTests {
    @Test func tiersDiffer() {
        let low = QualitySettings(RenderQuality(tier: .low)), high = QualitySettings(RenderQuality(tier: .high))
        #expect(low != high)
        #expect(low.shadowDistanceMetres < high.shadowDistanceMetres)
        #expect(!low.hazeOn && high.hazeOn)
        #expect(low.propRadiusScale < high.propRadiusScale)
    }

    @Test func shadowOverrideTurnsShadowsOff() {
        #expect(!QualitySettings(RenderQuality(tier: .high, shadows: false)).shadowsOn)
    }

    @Test func applyTogglesSunAndHaze() {
        let root = Entity()
        _ = WorldLook.attachLook(to: root, look: .london)
        let sun = root.children.first { $0.name == "lookSun" }
        QualitySettings(RenderQuality(tier: .high, shadows: false)).apply(to: root)
        #expect(sun?.components[DirectionalLightComponent.Shadow.self] == nil)
        QualitySettings(RenderQuality(tier: .high)).apply(to: root)
        #expect(sun?.components[DirectionalLightComponent.Shadow.self] != nil)
    }

    @Test func propRadiusScalesStreamer() {
        let root = Entity()
        _ = root
        // Scale arithmetic only; streaming itself is covered in RunSessionTests.
        #expect(QualitySettings(RenderQuality(tier: .low)).propRadiusScale * 250 == 150)
    }
}
