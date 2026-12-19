// Owner: gameplay-engineer. DEBUG tooling for the perf spike and the approval screenshot.
import CoreContracts
import Foundation
import Observation
import RealityKit
import simd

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
    static let farMetres: Float = 900
    static let fovDegrees: Float = 60

    @ObservationIgnored private var frameTimes: [Float] = []
    @ObservationIgnored private var elapsed: Float = 0

    struct Preset: Identifiable {
        let id: String
        let position: SIMD3<Float>
        let yawDegrees: Float
        let pitchDegrees: Float
    }

    /// Charlie Brown's Roundabout and the flyovers sit around (-150, 0, -400), north-west of the start.
    static let presets: [Preset] = [
        .init(id: "Start", position: [0, 3.2, 12], yawDegrees: 22, pitchDegrees: -3),
        .init(id: "Charlie Brown's", position: [-60, 30, -170], yawDegrees: 21, pitchDegrees: -7),
        .init(id: "Flyovers", position: [60, 20, -300], yawDegrees: 75, pitchDegrees: -6),
        .init(id: "Mid", position: [-2400, 8, -1000], yawDegrees: 70, pitchDegrees: -8),
    ]

    func load(routeSource: DataSource) async {
        do {
            let route = try TuningLoader(source: routeSource).loadRoute(SectionID("r1s1"))
            let geo = await Task.detached(priority: .userInitiated) { RouteWorldBuilder.geometry(for: route) }.value
            let world = try RouteWorldBuilder.build(geo)
            self.route = route
            self.world = world
            status = ""
        } catch {
            status = "Failed: \(error)"
        }
    }

    func apply(_ p: Preset) {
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

    /// Estimate of what the GPU draws: tiles whose bounding sphere intersects the view cone out to far.
    func visibleStats(_ world: BuiltWorld) -> (parts: Int, triangles: Int) {
        let fwd = forwardVector
        let halfDiag = Float(TileSink.tileSize) * 0.7072
        let cosHalf = cos((Self.fovDegrees * 1.6 / 2) * .pi / 180) // generous horizontal FOV for landscape
        var parts = 0, tris = 0
        for t in world.tiles {
            let d = t.centre - position
            let dist = simd_length(d)
            if dist - halfDiag > Self.farMetres { continue }
            if dist > halfDiag, simd_dot(d / dist, fwd) < cosHalf - sin(min(halfDiag / dist, 1)) { continue }
            parts += t.partCount; tris += t.triangles
        }
        return (parts, tris)
    }

    func frameStatsNow() -> (parts: Int, triangles: Int) {
        guard let world else { return (0, 0) }
        return visibleStats(world)
    }
}
