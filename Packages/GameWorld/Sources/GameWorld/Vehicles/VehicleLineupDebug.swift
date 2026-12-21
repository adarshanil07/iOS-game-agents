// Owner: gameplay-engineer. DEBUG-only: `-vehicleLineup YES` shows the new car models close up with no HUD (T-124 screenshots).
#if DEBUG && canImport(UIKit)
import CoreContracts
import Foundation
import RealityKit
import SwiftUI

@MainActor
enum VehicleLineupDebug {
    static func presentIfRequested() {
        guard UserDefaults.standard.bool(forKey: "vehicleLineup") else { return }
        DebugFullscreenWindow.present(VehicleLineupView())
    }
}

private struct VehicleLineupView: View {
    var body: some View {
        RealityView { content in
            guard let models = try? await SceneModels.load() else { return }
            content.camera = .virtual
            let ground = ModelEntity(mesh: .generatePlane(width: 40, depth: 40), materials: [SimpleMaterial(color: .darkGray, isMetallic: false)])
            content.add(ground)
            let sun = DirectionalLight()
            sun.light.intensity = 3000
            sun.look(at: .zero, from: [-4, 8, 6], relativeTo: nil)
            content.add(sun)
            let cars: [(VehicleKind, Vec3, SIMD3<Float>, Bool)] = [
                (.traffic(type: "estate"), Vec3(4.9, 1.83, 1.5), [-3, 0, 0], true),
                (.traffic(type: "blackCab"), Vec3(4.85, 1.94, 1.85), [3, 0, 0], false),
                (.player(CarID("saunter")), Vec3(4.7, 1.82, 1.45), [-3, 0, -7], false),
                (.player(CarID("errand")), Vec3(4.4, 1.8, 1.85), [3, 0, -7], false),
            ]
            for (kind, size, at, braking) in cars {
                guard let car = models.makeVehicle(for: kind, size: size, detailed: true), var rig = car.children.first.flatMap({ VehicleRig(model: $0) }) else { continue }
                rig.setBraking(braking)
                rig.pose(travelled: 1.0, steer: -0.25)
                car.position = at
                car.orientation = simd_quatf(angle: 0.5, axis: [0, 1, 0]) * simd_quatf(angle: 0.04, axis: [0, 0, 1])
                content.add(car)
            }
            let camera = PerspectiveCamera()
            camera.look(at: [0, 0.8, -3], from: [0, 3.5, 9], relativeTo: nil)
            content.add(camera)
        }
        .background(Color(white: 0.55))
        .ignoresSafeArea()
    }
}
#endif
