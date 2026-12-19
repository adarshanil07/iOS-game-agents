// Owner: gameplay-engineer. Named viewpoints over r1s1 used by the DEBUG preview, the screenshots and the perf test.
import simd

enum WorldView {
    static let farMetres: Float = 900
    static let nearMetres: Float = 0.3
    static let fovDegrees: Float = 60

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
        .init(id: "Mid", position: [-2400, 8, -1000], yawDegrees: 70, pitchDegrees: -8),
    ]
}
