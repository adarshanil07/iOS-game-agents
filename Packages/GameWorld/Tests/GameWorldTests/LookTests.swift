// Owner: gameplay-engineer. T-107 acceptance: sun, sky colours, haze range, replacement of the placeholder sun.
import RealityKit
import Testing
import simd
@testable import GameWorld

@MainActor
struct LookTests {
    @Test func sunIsAboutFortyDegreesUp() {
        let up = asin(LookTuning.london.towardSun.y) * 180 / .pi
        #expect(abs(up - 40) < 0.01)
        #expect(abs(simd_length(LookTuning.london.towardSun) - 1) < 1e-5)
    }

    @Test func skyRunsFromHorizonHazeToZenithBlue() {
        let look = LookTuning.london
        #expect(SkyGradient.colour(elevation: 1, look) == look.skyZenith)
        #expect(SkyGradient.colour(elevation: 0, look) == look.skyHorizon)
        #expect(abs(look.skyZenith.x * 255 - 0x8F) < 1 && abs(look.skyHorizon.z * 255 - 0xE2) < 1)
    }

    @Test func hazeShellsStartNear250AndReachFullByAbout700() {
        let shells = HazeShells.shells(.london)
        #expect(shells.count == 3)
        #expect(shells.first!.radius > 250 && shells.first!.radius < 350)
        #expect(shells.last!.radius <= 700 && shells.last!.radius > 680)
        let coverage = 1 - shells.reduce(Float(1)) { $0 * (1 - $1.opacity) }
        #expect(coverage > 0.94 && coverage < 0.96)
        #expect(shells.allSatisfy { $0.opacity > 0 && $0.opacity < 1 })
    }

    @Test func hazeStaysInsideCameraFarPlane() {
        #expect(HazeShells.shells(.london).allSatisfy { $0.radius < WorldView.farMetres * 0.9 })
    }

    @Test func attachReplacesPlaceholderSunWithShadowedSun() {
        let root = Entity()
        root.addChild(DirectionalLight())
        let report = WorldLook.attach(to: root, look: .london, environment: (nil, false))
        #expect(root.children.filter { $0 is DirectionalLight }.isEmpty)
        let sun = root.children.first { $0.name == "lookSun" }
        #expect(sun?.components[DirectionalLightComponent.self] != nil)
        let shadow = sun?.components[DirectionalLightComponent.Shadow.self]
        #expect(shadow?.shadowProjection == .automatic(maximumDistance: 60))
        #expect(report.hazeShells == 0) // no camera in this scene
    }

    @Test func attachAddsHazeWhenACameraExists() {
        let root = Entity()
        root.addChild(PerspectiveCamera())
        let report = WorldLook.attach(to: root, look: .london, environment: (nil, false))
        #expect(report.hazeShells == 3)
        #expect(root.findEntity(named: "lookHaze")?.children.count == 3)
    }
}
