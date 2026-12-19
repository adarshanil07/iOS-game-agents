// Owner: gameplay-engineer. Starter from T-003: an empty placeholder scene (road strip, grass, one box car).
import CoreContracts
import RealityKit
import SwiftUI

/// The 3D view of a run. Starter: static placeholder scene; the world-rendering task replaces it with
/// route meshes built from `RouteSectionData` and entities synced from `RunState`.
public struct GameWorldView: View {
    public init() {}

    public var body: some View {
        #if DEBUG
        debugBody
        #else
        placeholder
        #endif
    }

    #if DEBUG
    /// Reads `routes/` from the app bundle (T-020b copies `data/routes` there).
    private static func bundledRouteSource() -> DataSource? {
        guard let dir = Bundle.main.url(forResource: "routes", withExtension: nil) else { return nil }
        return DataSource.directory(dir)
    }
    #endif

    #if DEBUG
    @ViewBuilder private var debugView: some View {
        if DebugLaunch.drive {
            DriveDebugView()
        } else if DebugLaunch.preview, let source = Self.bundledRouteSource() {
            WorldPreviewView(routeSource: source, initialPreset: UserDefaults.standard.string(forKey: "worldPreviewPreset"))
        }
    }

    @ViewBuilder private var debugBody: some View {
        if DebugLaunch.drive || DebugLaunch.preview {
            #if canImport(UIKit)
            if DebugLaunch.fullscreen {
                Color.clear.task { DebugFullscreenWindow.present(debugView) }
            } else {
                debugView
            }
            #else
            debugView
            #endif
        } else {
            placeholder
        }
    }
    #endif

    private var placeholder: some View {
        RealityView { content in
            content.camera = .virtual
            content.add(PlaceholderScene.make())
        }
        .ignoresSafeArea()
        .accessibilityIdentifier("gameWorld")
    }
}

@MainActor
enum PlaceholderScene {
    static func make() -> Entity {
        let root = Entity()
        root.name = "placeholderRoot"

        let grass = ModelEntity(mesh: .generatePlane(width: 600, depth: 600),
                                materials: [SimpleMaterial(color: .init(red: 0.45, green: 0.7, blue: 0.35, alpha: 1), isMetallic: false)])
        grass.position = [0, -0.02, -250]

        let road = ModelEntity(mesh: .generatePlane(width: 11, depth: 600),
                               materials: [SimpleMaterial(color: .init(white: 0.25, alpha: 1), isMetallic: false)])
        road.position = [0, 0, -250]

        let car = ModelEntity(mesh: .generateBox(width: 1.75, height: 1.5, depth: 3.9, cornerRadius: 0.35),
                              materials: [SimpleMaterial(color: .init(red: 1, green: 0.8, blue: 0.1, alpha: 1), isMetallic: false)])
        car.name = "playerPlaceholder"
        car.position = [-1.8, 0.75, 0]

        let camera = PerspectiveCamera()
        camera.look(at: [-1.8, 1, -12], from: [-1.8, 3.2, 8], relativeTo: nil)

        let sun = DirectionalLight()
        sun.light.intensity = 4000
        sun.look(at: .zero, from: [20, 40, 20], relativeTo: nil)

        for entity in [grass, road, car, camera, sun] as [Entity] { root.addChild(entity) }
        return root
    }
}
