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

    @Test func attachTwiceLeavesOneSunOneSkyLightOneHazeSet() async throws {
        let image = try #require(SkyGradient.equirectangular(width: 16, .london))
        let resource = try await EnvironmentResource(equirectangular: image)
        let root = Entity()
        root.addChild(PerspectiveCamera())
        root.addChild(DirectionalLight())
        for _ in 0..<2 { WorldLook.attach(to: root, look: .london, environment: (resource, false)) }
        #expect(root.children.filter { $0.name == "lookSun" }.count == 1)
        #expect(root.children.filter { $0.name == "lookIBL" }.count == 1)
        #expect(root.children.filter { $0.name == "lookHaze" }.count == 1)
        #expect(root.children.filter { $0 is DirectionalLight }.isEmpty)
        #expect(root.components[ImageBasedLightReceiverComponent.self] != nil)
    }

    @Test func missingSkyLightFallsBackToNoIBLAndNoReceiver() {
        let root = Entity()
        let report = WorldLook.attach(to: root, look: .london, environment: (nil, false))
        #expect(!report.usedSkyHDR)
        #expect(root.findEntity(named: "lookIBL") == nil)
        #expect(root.components[ImageBasedLightReceiverComponent.self] == nil)
        #expect(root.findEntity(named: "lookSun") != nil) // the sun still works without a sky light
    }

    @Test func gradientSkyLightIsNotReportedAsHDR() async throws {
        let (resource, fromHDR) = await WorldLook.environment(.london)
        // No sky HDR is bundled yet on this branch, or it is; either way the flag must match the source.
        #expect(resource != nil)
        let root = Entity()
        let report = WorldLook.attach(to: root, look: .london, environment: (resource, fromHDR))
        #expect(report.usedSkyHDR == fromHDR)
        #expect(root.findEntity(named: "lookIBL") != nil)
    }

    @Test func fadeTextureExistsAndNeverBrightensWithHeight() {
        #expect(HazeShells.fadeTexture() != nil)
        let bytes = HazeShells.fadeBytes() // row 0 is the top
        #expect(bytes.first! < 8 && bytes.last! == 255)
        #expect(zip(bytes, bytes.dropFirst()).allSatisfy { $0 <= $1 })
    }

    @Test func hazeFollowSystemMovesShellToCameraXZAtGroundLevel() throws {
        let root = Entity()
        let camera = PerspectiveCamera()
        camera.position = [12, 3, -40]
        root.addChild(camera)
        let holder = HazeShells.make(look: .london, follow: camera)
        root.addChild(holder)
        let shell = try #require(holder.children.first)
        HazeFollowSystem.follow(shell)
        let p = shell.position(relativeTo: nil)
        #expect(p.x == 12 && p.z == -40 && p.y == 0)
    }
}
