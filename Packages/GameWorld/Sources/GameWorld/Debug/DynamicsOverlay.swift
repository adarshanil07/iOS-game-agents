// Owner: gameplay-engineer (T-095). DEBUG-only readout of the vehicle dynamics; never compiled into Release.
#if DEBUG
import CoreContracts
import SwiftUI

/// Text lines for the dynamics overlay, kept separate from the view so they are testable.
enum DynamicsOverlayText {
    static func lines(_ d: VehicleDynamicsState?) -> [String] {
        guard let d else { return ["dynamics: none"] }
        let deg = 180 / Double.pi
        var assists: [String] = []
        if d.assistsActive.contains(.abs) { assists.append("ABS") }
        if d.assistsActive.contains(.traction) { assists.append("TC") }
        if d.assistsActive.contains(.stability) { assists.append("ESC") }
        if d.assistsActive.contains(.steering) { assists.append("STR") }
        if d.assistsActive.contains(.counterSteer) { assists.append("CS") }
        return [
            String(format: "speed %.1f m/s  gear %d  rpm %.0f", d.forwardMps, d.gear, d.rpm),
            String(format: "slip F %+.1f  R %+.1f deg  lat %+.1f m/s", d.slipAngleFront * deg, d.slipAngleRear * deg, d.lateralMps),
            "assists " + (assists.isEmpty ? "-" : assists.joined(separator: " "))
                + (d.handbrakeEngaged ? "  HB" : "") + (d.isDrifting ? "  DRIFT" : ""),
        ]
    }
}

/// Monospaced overlay reading `VehicleDynamicsState`.
struct DynamicsOverlay: View {
    let dynamics: VehicleDynamicsState?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(DynamicsOverlayText.lines(dynamics).enumerated()), id: \.offset) { _, line in
                Text(line).font(.caption2.monospaced())
            }
        }
        .accessibilityHidden(true)
    }
}
#endif
