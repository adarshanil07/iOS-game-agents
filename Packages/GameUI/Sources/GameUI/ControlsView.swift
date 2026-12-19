// Owner: platform-ui-engineer. Drag-steer zone (left half) and GAS / BRAKE pedals (bottom right).
import SwiftUI

struct ControlsView: View {
    let model: RunViewModel
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        let pedals = model.tuning.controls.pedals
        let scale = model.controlScale
        let inset = pedals.safeAreaInsetPoints
        let highlight = model.tutorial.highlight
        let reduceMotion = model.settings.reduceMotion(system: systemReduceMotion)
        GeometryReader { geo in
            ZStack(alignment: .bottomTrailing) {
                // Steer zone: the whole left half, behind the HUD.
                HStack(spacing: 0) {
                    Color.clear
                        .frame(width: geo.size.width / 2)
                        .contentShape(.rect)
                        .overlay { if highlight == "steerZone" { SteerHint(reduceMotion: reduceMotion) } }
                        .gesture(
                            DragGesture(minimumDistance: 0)
                                .onChanged { model.drag($0.translation.width) }
                                .onEnded { _ in model.endDrag() }
                        )
                        .accessibilityElement()
                        .accessibilityLabel("Steering area")
                        .accessibilityHint("Drag left or right to steer")
                        .accessibilityIdentifier("steerZone")
                    Spacer(minLength: 0)
                }
                HStack(alignment: .bottom, spacing: 16) {
                    Pedal(title: "BRAKE", icon: "chevron.down.circle.fill",
                          diameter: max(pedals.brakeDiameterPoints * scale, pedals.minHitTargetPoints),
                          tint: .red, highlighted: highlight == "brakePedal", reduceMotion: reduceMotion,
                          id: "brakePedal") { model.brake($0) }
                    Pedal(title: "GAS", icon: "chevron.up.circle.fill",
                          diameter: max(pedals.gasDiameterPoints * scale, pedals.minHitTargetPoints),
                          tint: Color(model.palette.good), highlighted: highlight == "gasPedal",
                          reduceMotion: reduceMotion, id: "gasPedal") { model.gas($0) }
                }
                .padding(.trailing, inset)
                .padding(.bottom, inset / 2)
            }
        }
        .accessibilityIdentifier("controls")
    }
}

private struct SteerHint: View {
    let reduceMotion: Bool
    @State private var on = false
    var body: some View {
        HStack(spacing: 60) {
            Image(systemName: "chevron.left.2"); Image(systemName: "hand.draw.fill"); Image(systemName: "chevron.right.2")
        }
        .font(.system(size: 34, weight: .bold)).foregroundStyle(.white.opacity(on ? 0.9 : 0.5))
        .padding(.vertical, 16).padding(.horizontal, 24)
        .background(.black.opacity(0.35), in: .capsule)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .onAppear { if !reduceMotion { withAnimation(.easeInOut(duration: 0.7).repeatForever()) { on = true } } else { on = true } }
    }
}

struct Pedal: View {
    var title: String
    var icon: String
    var diameter: Double
    var tint: Color
    var highlighted: Bool
    var reduceMotion: Bool
    var id: String
    var onHold: (Bool) -> Void
    @State private var held = false
    @State private var pulse = false

    var body: some View {
        ZStack {
            Circle().fill(tint.opacity(held ? 1 : 0.7))
            Circle().stroke(.white.opacity(0.9), lineWidth: highlighted ? 6 : 3)
            VStack(spacing: 0) {
                Image(systemName: icon).font(.system(size: diameter * 0.32, weight: .bold))
                Text(title).font(.system(size: max(17, diameter * 0.17), weight: .heavy, design: .rounded))
            }
            .foregroundStyle(.white)
        }
        .frame(width: diameter, height: diameter)
        .scaleEffect(held ? 0.94 : (highlighted && pulse ? 1.1 : 1))
        .contentShape(.circle)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if !held { held = true; onHold(true) } }
                .onEnded { _ in held = false; onHold(false) }
        )
        .accessibilityElement()
        .accessibilityLabel(title == "GAS" ? "Gas pedal" : "Brake pedal")
        .accessibilityHint("Hold to \(title == "GAS" ? "accelerate" : "brake")")
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier(id)
        .onChange(of: highlighted) { _, now in
            if now && !reduceMotion { withAnimation(.easeInOut(duration: 0.6).repeatForever()) { pulse = true } }
            else { withAnimation(nil) { pulse = false } }
        }
        .onAppear {
            if highlighted && !reduceMotion { withAnimation(.easeInOut(duration: 0.6).repeatForever()) { pulse = true } }
        }
    }
}
