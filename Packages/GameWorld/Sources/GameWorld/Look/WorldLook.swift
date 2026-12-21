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

    /// Synchronous part of the look: sun and shadows, sky dome paint and haze. Safe to call more than once.
    /// Call right after the scene content exists, so the first frame already has the sun; then call `attachEnvironment`.
    @discardableResult
    public static func attachLook(to root: Entity) -> Report {
        #if DEBUG
        LookDebug.presentDriveIfRequested()
        #endif
        return attachLook(to: root, look: .london)
    }

    /// Adds the sky light (HDR when bundled, else the gradient). Replaces any earlier sky light. Does nothing once cancelled.
    @discardableResult
    public static func attachEnvironment(to root: Entity) async -> Report {
        let look = LookTuning.london
        let env = await environment(look)
        var report = Report()
        guard !Task.isCancelled else { return report }
        report.usedSkyHDR = applyEnvironment(env, to: root, look: look)
        return report
    }

    /// Both steps in one call.
    @discardableResult
    public static func attach(to root: Entity) async -> Report {
        var report = attachLook(to: root)
        report.usedSkyHDR = await attachEnvironment(to: root).usedSkyHDR
        return report
    }

    @discardableResult
    static func attach(to root: Entity, look: LookTuning, environment: (resource: EnvironmentResource?, fromHDR: Bool)) -> Report {
        var report = attachLook(to: root, look: look)
        report.usedSkyHDR = applyEnvironment(environment, to: root, look: look)
        return report
    }

    /// Rebuilt by every `attachLook`. The sky light (`lookIBL`) is replaced by `applyEnvironment` instead, so it survives until the swap.
    static let ownedNames: Set<String> = ["lookSun", "lookHaze"]

    static func attachLook(to root: Entity, look: LookTuning) -> Report {
        var report = Report()
        // Our own earlier entities and the placeholder sun the session adds.
        for child in Array(root.children) where child is DirectionalLight || ownedNames.contains(child.name) {
            child.removeFromParent()
        }
        root.addChild(makeSun(look))
        if let sky = root.findEntity(named: "sky") as? ModelEntity { paint(sky, look) }
        if let camera = Self.firstCamera(in: root) {
            root.addChild(HazeShells.make(look: look, follow: camera))
            report.hazeShells = HazeShells.shells(look).count
        }
        return report
    }

    /// Swaps in the sky light. Returns true when it came from the bundled HDR.
    static func applyEnvironment(_ environment: (resource: EnvironmentResource?, fromHDR: Bool), to root: Entity, look: LookTuning) -> Bool {
        for child in Array(root.children) where child.name == "lookIBL" { child.removeFromParent() }
        guard let resource = environment.resource else {
            root.components.remove(ImageBasedLightReceiverComponent.self)
            return false
        }
        let ibl = Entity()
        ibl.name = "lookIBL"
        ibl.components.set(ImageBasedLightComponent(source: .single(resource), intensityExponent: look.iblIntensityExponent))
        root.addChild(ibl)
        // Set on the root; whether RealityKit applies it to descendants (including props streamed in later) is in the T-107 report.
        root.components.set(ImageBasedLightReceiverComponent(imageBasedLight: ibl))
        return environment.fromHDR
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
