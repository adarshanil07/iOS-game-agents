// Owner: gameplay-engineer. DEBUG tooling for the perf spike and the approval screenshot.
import CoreContracts
import Foundation
import Observation
import RealityKit
import simd

#if DEBUG

/// Owns the debug free-fly camera and the frame-time / draw-call numbers shown on the preview.
@MainActor
@Observable
final class WorldPreviewModel {
    var status = "Loading r1s1..."
    var stats = ""
    var poseText = ""

    @ObservationIgnored let camera = PerspectiveCamera()
    @ObservationIgnored private(set) var world: BuiltWorld?
    @ObservationIgnored private(set) var route: RouteSectionData?
    var position = SIMD3<Float>(0, 3, 10)
    var yaw: Float = 0
    var pitch: Float = 0

    @ObservationIgnored private var frameTimes: [Float] = []
    @ObservationIgnored private var elapsed: Float = 0

    static var presets: [WorldView.Preset] { WorldView.presets }
    static let farMetres = WorldView.farMetres
    static let fovDegrees = WorldView.fovDegrees

    func load(routeSource: DataSource) async {
        do {
            try Task.checkCancellation()
            let route = try TuningLoader(source: routeSource).loadRoute(SectionID("r1s1"))
            // A detached task does not inherit cancellation, so pass it on and check again before main-actor work.
            let work = Task.detached(priority: .userInitiated) { try RouteWorldBuilder.geometryOrThrow(for: route) }
            let geo = try await withTaskCancellationHandler { try await work.value } onCancel: { work.cancel() }
            try Task.checkCancellation()
            let materials = try await SurfaceMaterials.textured()
            try Task.checkCancellation()
            let world = try RouteWorldBuilder.build(geo, materials: materials)
            self.route = route
            self.world = world
            status = ""
        } catch is CancellationError {
            // The view went away: leave everything as it was.
        } catch {
            status = "Failed: \(error)"
        }
    }

    func apply(_ p: WorldView.Preset) {
        position = p.position
        yaw = p.yawDegrees * .pi / 180
        pitch = p.pitchDegrees * .pi / 180
        updateCamera()
    }

    func look(deltaX: Float, deltaY: Float) {
        yaw -= deltaX * 0.005
        pitch = max(-1.5, min(1.5, pitch - deltaY * 0.005))
        updateCamera()
    }

    /// Moves along the view direction (`forward`), the right vector (`strafe`) and world up.
    func move(forward: Float, strafe: Float = 0, up: Float = 0) {
        position += forwardVector * forward + rightVector * strafe + SIMD3<Float>(0, up, 0)
        updateCamera()
    }

    /// Forward vector for yaw (radians, 0 = north = -Z) and pitch.
    var forwardVector: SIMD3<Float> {
        SIMD3<Float>(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
    }
    var rightVector: SIMD3<Float> { SIMD3<Float>(cos(yaw), 0, -sin(yaw)) }

    func updateCamera() {
        camera.position = position
        camera.orientation = simd_quatf(angle: yaw, axis: [0, 1, 0]) * simd_quatf(angle: pitch, axis: [1, 0, 0])
        poseText = String(format: "pos %.0f %.0f %.0f yaw %.0f pitch %.0f", position.x, position.y, position.z,
                          yaw * 180 / .pi, pitch * 180 / .pi)
    }

    func configureCamera() {
        camera.camera.fieldOfViewInDegrees = Self.fovDegrees
        camera.camera.near = 0.3
        camera.camera.far = Self.farMetres
        updateCamera()
    }

    /// Called every rendered frame.
    func frame(deltaTime: Float) {
        frameTimes.append(deltaTime)
        elapsed += deltaTime
        guard elapsed >= 1, let world else { return }
        let sorted = frameTimes.sorted()
        let avg = frameTimes.reduce(0, +) / Float(frameTimes.count)
        let p95 = sorted[min(sorted.count - 1, Int(Float(sorted.count) * 0.95))]
        let vis = visibleStats(world)
        stats = String(format: "%.1f ms avg  %.1f ms p95  %d fps | draw calls ~%d  tris %dk (scene %dk, %d parts)",
                       avg * 1000, p95 * 1000, Int(1 / max(avg, 0.0001)), vis.parts, vis.triangles / 1000,
                       world.totalTriangles / 1000, world.totalParts)
        frameTimes.removeAll(keepingCapacity: true)
        elapsed = 0
    }

    func visibleStats(_ world: BuiltWorld) -> (parts: Int, triangles: Int) {
        world.visible(from: position, forward: forwardVector, fovDegrees: Self.fovDegrees, far: Self.farMetres)
    }

    func frameStatsNow() -> (parts: Int, triangles: Int) {
        guard let world else { return (0, 0) }
        return visibleStats(world)
    }
}

#endif
