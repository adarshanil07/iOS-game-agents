import Testing
import CoreContracts
import GameCore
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

    @Test func runSessionAppliesSetQuality() async throws {
        let root = repoRoot()
        let setup = RunSetup(mode: .freeRoam, sections: [SectionID("r1s1")], car: CarID("nippy"), ranked: false, seed: 1_406_001,
                             gameClock: GameClock(weekday: 2, secondsSinceMidnight: 12 * 3600))
        let session = try await RunSession.load(setup: setup, tuningSource: .directory(root.appending(path: "data/tuning")),
                                                routeSource: .directory(root.appending(path: "data/routes")))
        _ = WorldLook.attachLook(to: session.root, look: .london)
        let sun = try #require(session.root.children.first { $0.name == "lookSun" })
        let haze = try #require(session.root.children.first { $0.name == "lookHaze" })

        session.setQuality(RenderQuality(tier: .low))
        #expect(session.props.radiusScale == 0.6)
        let buildings = try #require(session.props.buildings)
        #expect(abs(buildings.effectiveRadius - WorldView.propActivateMetres * 0.6) < 0.01)   // Low shrinks the building radius
        #expect(!haze.isEnabled)
        #expect(sun.components[DirectionalLightComponent.Shadow.self] != nil)   // low keeps near shadows (reduced distance)

        session.setQuality(RenderQuality(tier: .high))
        #expect(session.props.radiusScale == 1)
        #expect(buildings.effectiveRadius == WorldView.propActivateMetres)
        #expect(haze.isEnabled)
        #expect(sun.components[DirectionalLightComponent.Shadow.self] != nil)
    }
}
