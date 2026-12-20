// Owner: gameplay-engineer. Named viewpoints over r1s1 used by the DEBUG preview, the screenshots and the perf test.
import RealityKit
import simd

enum WorldView {
    static let farMetres: Float = 900
    static let nearMetres: Float = 0.3
    static let fovDegrees: Float = 60
    /// Props (signs, cameras, vans) exist only within this distance of the player; they go again beyond `propDropMetres`.
    static let propActivateMetres: Float = 450
    static let propDropMetres: Float = 550

    /// The sky: a flat-colour dome around the camera. `RealityViewCameraContent` has no background-colour setting
    /// (checked in the iOS 26 SDK), so a dome is the way. Its front faces are culled so only the inside is drawn
    /// (half the triangles and no second layer of overdraw compared with drawing both sides).
    @MainActor
    static func makeSky() -> ModelEntity {
        var material = UnlitMaterial(color: .init(red: 0.62, green: 0.78, blue: 0.92, alpha: 1))
        material.faceCulling = .front
        let sky = ModelEntity(mesh: .generateSphere(radius: farMetres * 0.9), materials: [material])
        sky.name = "sky"
        return sky
    }

    struct Preset: Identifiable {
        let id: String
        let position: SIMD3<Float>
        let yawDegrees: Float
        let pitchDegrees: Float

        /// Forward vector for yaw (radians, 0 = north = -Z) and pitch.
        var forward: SIMD3<Float> {
            let yaw = yawDegrees * .pi / 180, pitch = pitchDegrees * .pi / 180
            return SIMD3<Float>(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))
        }
    }

    /// Charlie Brown's Roundabout (about -140, 0, -440) and the flyovers around it, north-west of the start.
    static let presets: [Preset] = [
        .init(id: "Start", position: [0, 3.2, 12], yawDegrees: 22, pitchDegrees: -3),
        .init(id: "Charlie Brown's", position: [-80, 30, -380], yawDegrees: 50, pitchDegrees: -22),
        .init(id: "Flyovers", position: [60, 20, -300], yawDegrees: 75, pitchDegrees: -6),
        .init(id: "Charlie close", position: [-140, 24, -380], yawDegrees: 0, pitchDegrees: -50),
        .init(id: "Merge", position: [-2270, 2.2, -850], yawDegrees: 56, pitchDegrees: -5),
        // The two lane drops (route 1750 m and 3807 m): driver's seat 45 m before, 25 m into, and 28 m up above.
        .init(id: "Drop1 approach", position: [-1353.9, 1.3, -615.8], yawDegrees: 97, pitchDegrees: -2),
        .init(id: "Drop1 inside", position: [-1423.4, 1.3, -607.2], yawDegrees: 97, pitchDegrees: -2),
        .init(id: "Drop1 high", position: [-1368.8, 28, -613.9], yawDegrees: 97, pitchDegrees: -30),
        .init(id: "Drop2 approach", position: [-3264.9, 1.3, -1180.7], yawDegrees: 90.9, pitchDegrees: -2),
        .init(id: "Drop2 inside", position: [-3334.9, 1.3, -1179.6], yawDegrees: 90.9, pitchDegrees: -2),
        .init(id: "Drop2 high", position: [-3279.9, 28, -1180.5], yawDegrees: 90.9, pitchDegrees: -30),
        // T-077: chase-camera heights at the underpass portals (3.7 to 3.95 km) and at the lane adds.
        .init(id: "Portal in", position: [-3657.3, 2.6, -1177.1], yawDegrees: 75.6, pitchDegrees: -3),
        .init(id: "Portal in right", position: [-3661.2, 2.6, -1181.8], yawDegrees: 75.6, pitchDegrees: -3),
        .init(id: "Cutting", position: [-3720.4, -2.2, -1192.8], yawDegrees: 72.2, pitchDegrees: -3),
        .init(id: "Cutting right", position: [-3728.8, -2.9, -1199.3], yawDegrees: 72.2, pitchDegrees: -3),
        .init(id: "Underpass", position: [-3792.8, -6.0, -1219.1], yawDegrees: 64.5, pitchDegrees: -3),
        .init(id: "Underpass left", position: [-3785.4, -5.2, -1211.5], yawDegrees: 64.5, pitchDegrees: -3),
        .init(id: "Portal out", position: [-3897.3, -1.4, -1280.2], yawDegrees: 49.9, pitchDegrees: -3),
        .init(id: "Portal out right", position: [-3902.7, -0.6, -1289.4], yawDegrees: 49.9, pitchDegrees: -3),
        .init(id: "LaneAdd rt20", position: [-4126.5, 2.6, -1478.0], yawDegrees: 48.3, pitchDegrees: -3),
        .init(id: "LaneAdd rt20 left", position: [-4136.4, 2.6, -1481.9], yawDegrees: 48.3, pitchDegrees: -3),
        .init(id: "LaneAdd rt06", position: [-658.3, 2.6, -672.0], yawDegrees: 73.5, pitchDegrees: -3),
        .init(id: "LaneAdd rt07", position: [-937.8, 2.6, -725.9], yawDegrees: 97.7, pitchDegrees: -3),
        .init(id: "Mid", position: [-2400, 8, -1000], yawDegrees: 70, pitchDegrees: -8),
    ]
}
