// Owner: gameplay-engineer. DEBUG-only entry into the world: launch with `-worldPreview YES`
// (optional `-worldPreviewPreset "Charlie Brown's"`). Not part of the shipping flow.
import CoreContracts
import Foundation
import RealityKit
import SwiftUI

#if DEBUG

public struct WorldPreviewView: View {
    @State private var model = WorldPreviewModel()
    @State private var updateSub: EventSubscription?
    @State private var holder = Entity()
    private let routeSource: DataSource
    private let initialPreset: String?

    public init(routeSource: DataSource, initialPreset: String? = nil) {
        self.routeSource = routeSource
        self.initialPreset = initialPreset
    }

    public var body: some View {
        ZStack(alignment: .topLeading) {
            RealityView { content in
                content.camera = .virtual
                model.configureCamera()
                var skyMaterial = UnlitMaterial(color: .init(red: 0.62, green: 0.78, blue: 0.92, alpha: 1))
                skyMaterial.faceCulling = .none
                let sky = ModelEntity(mesh: .generateSphere(radius: WorldPreviewModel.farMetres * 0.9), materials: [skyMaterial])
                model.camera.addChild(sky)
                content.add(model.camera)
                let sun = DirectionalLight()
                sun.light.intensity = 3500
                sun.look(at: .zero, from: [-30, 80, 40], relativeTo: nil)
                sun.shadow = nil
                content.add(sun)
                updateSub = content.subscribe(to: SceneEvents.Update.self) { event in
                    model.frame(deltaTime: Float(event.deltaTime))
                }
                if let preset = WorldView.presets.first(where: { $0.id == initialPreset }) ?? WorldView.presets.first {
                    model.apply(preset)
                }
                content.add(holder)
            }
            .task {
                // Cancelled with the view; the geometry build runs off the main actor inside `load`.
                await model.load(routeSource: routeSource)
                if let world = model.world, !Task.isCancelled { holder.addChild(world.root) }
            }
            .gesture(DragGesture().onChanged { v in
                model.look(deltaX: Float(v.translation.width) * 0.12, deltaY: Float(v.translation.height) * 0.12)
            })
            .ignoresSafeArea()
            .accessibilityIdentifier("worldPreview")

            if !UserDefaults.standard.bool(forKey: "worldPreviewHideUI") {
            VStack(alignment: .leading, spacing: 6) {
                if !model.status.isEmpty { Text(model.status) }
                Text(model.stats).font(.caption.monospaced())
                Text(model.poseText).font(.caption2.monospaced())
                HStack {
                    ForEach(WorldPreviewModel.presets) { p in
                        Button(p.id) { model.apply(p) }.buttonStyle(.bordered)
                    }
                }
                HStack {
                    Button("Fwd") { model.move(forward: 40) }
                    Button("Back") { model.move(forward: -40) }
                    Button("Up") { model.move(forward: 0, up: 10) }
                    Button("Down") { model.move(forward: 0, up: -10) }
                }.buttonStyle(.bordered)
            }
            .padding(8)
            .foregroundStyle(.white)
            .shadow(radius: 2)
            }
        }
    }
}

#endif
