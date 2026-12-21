// Owner: gameplay-engineer. One call that gives a run's scene its sun, shadows, sky light, sky dome and haze (T-107).
import CoreGraphics
import Foundation
import RealityKit
import WorldAssets

@MainActor
public enum WorldLook {
    /// Names of the sky HDRs art-audio adds under WorldAssets (T-117); the gradient light is used when they are missing.
    static let skyHDRName = "sky_overcast"

    /// Result of an attach, for tests and the report.
    public struct Report: Sendable {
        public var hazeShells = 0
        public var usedSkyHDR = false
    }

    /// Replaces the session's placeholder sun, adds the sky light and shadows, repaints the sky dome and applies haze.
    /// Call once after the scene content exists. `root` is the entity that holds the world, vehicles and camera.
    @discardableResult
    public static func attach(to root: Entity) async -> Report {
        #if DEBUG
        LookDebug.presentDriveIfRequested()
        #endif
        return attach(to: root, look: .london, environment: await environment(.london))
    }

    @discardableResult
    static func attach(to root: Entity, look: LookTuning, environment: (resource: EnvironmentResource?, fromHDR: Bool)) -> Report {
        var report = Report()
        // The placeholder sun the session adds, and any sky dome made by `WorldView.makeSky`.
        for child in Array(root.children) where child is DirectionalLight { child.removeFromParent() }
        root.addChild(makeSun(look))

        if let resource = environment.resource {
            let ibl = Entity()
            ibl.name = "lookIBL"
            ibl.components.set(ImageBasedLightComponent(source: .single(resource), intensityExponent: look.iblIntensityExponent))
            root.addChild(ibl)
            root.components.set(ImageBasedLightReceiverComponent(imageBasedLight: ibl))
            report.usedSkyHDR = environment.fromHDR
        }
        if let sky = root.findEntity(named: "sky") as? ModelEntity { paint(sky, look) }
        if let camera = Self.firstCamera(in: root) {
            root.addChild(HazeShells.make(look: look, follow: camera))
            report.hazeShells = HazeShells.shells(look).count
        }
        return report
    }

    private static func firstCamera(in root: Entity) -> Entity? {
        root.children.first { $0 is PerspectiveCamera }
    }

    static func makeSun(_ look: LookTuning) -> Entity {
        let sun = Entity()
        sun.name = "lookSun"
        var light = DirectionalLightComponent(color: .init(red: CGFloat(look.sunColour.x), green: CGFloat(look.sunColour.y),
                                                           blue: CGFloat(look.sunColour.z), alpha: 1),
                                              intensity: look.sunIntensity)
        light.isRealWorldProxy = false
        sun.components.set(light)
        sun.components.set(DirectionalLightComponent.Shadow(shadowProjection: .automatic(maximumDistance: look.shadowDistanceMetres),
                                                             depthBias: look.shadowDepthBias))
        sun.look(at: .zero, from: look.towardSun * 100, relativeTo: nil)
        return sun
    }

    private static func paint(_ sky: ModelEntity, _ look: LookTuning) {
        guard let image = SkyGradient.verticalImage(width: 4, rows: 256, look),
              let texture = try? TextureResource(image: image, withName: nil, options: .init(semantic: .color))
        else { return }
        var material = UnlitMaterial()
        material.color = .init(tint: .white, texture: .init(texture))
        material.faceCulling = .front
        sky.model?.materials = [material]
    }

    /// The sky HDR when it is bundled, else a generated gradient light. Never throws: no light is still a valid scene.
    static func environment(_ look: LookTuning) async -> (resource: EnvironmentResource?, fromHDR: Bool) {
        if let resource = try? await EnvironmentResource(named: skyHDRName, in: WorldAssets.bundle) { return (resource, true) }
        if let image = SkyGradient.equirectangular(width: 256, look),
           let resource = try? await EnvironmentResource(equirectangular: image) { return (resource, false) }
        return (nil, false)
    }
}
