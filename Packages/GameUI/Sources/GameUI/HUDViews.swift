// Owner: platform-ui-engineer. HUD overlay drawn from `HUDSnapshot` (GDD 3.5).
import CoreContracts
import SwiftUI

extension Color {
    init(_ c: RGB) { self.init(.sRGB, red: c.r, green: c.g, blue: c.b) }
}

/// Text with a dark outline so it reads over any scenery.
private struct OutlinedText: View {
    var text: String
    var size: CGFloat
    var weight: Font.Weight = .bold
    var colour: Color = .white
    @ScaledMetric(relativeTo: .title) private var scale: CGFloat = 1
    var body: some View {
        Text(text)
            .font(.system(size: max(size, 17) * min(scale, 1.4), weight: weight, design: .rounded))
            .monospacedDigit()
            .foregroundStyle(colour)
            .shadow(color: .black.opacity(0.85), radius: 0, x: 1, y: 1)
            .shadow(color: .black.opacity(0.85), radius: 0, x: -1, y: -1)
            .shadow(color: .black.opacity(0.5), radius: 3)
    }
}

struct HUDView: View {
    let model: RunViewModel
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        let hud = model.hud
        let palette = model.palette
        let reduceMotion = model.settings.reduceMotion(system: systemReduceMotion)
        ZStack {
            // Top row
            VStack(spacing: 4) {
                HStack(alignment: .top) {
                    HStack(spacing: 8) {
                        PauseButton(model: model)
                        if !model.tutorial.isFinished && model.tuning.tutorial.skipButtonVisible { SkipButton(model: model) }
                    }
                    Spacer()
                    VStack(spacing: 2) {
                        OutlinedText(text: HUDFormatting.clock(hud.drivenSeconds), size: 34)
                            .accessibilityLabel("Time \(HUDFormatting.clock(hud.drivenSeconds))")
                        if let p = HUDFormatting.penalties(hud.penaltySeconds) {
                            Label { OutlinedText(text: p, size: 20, colour: Color(palette.warning)) }
                                icon: { Image(systemName: "plus.circle.fill").foregroundStyle(Color(palette.warning)) }
                                .accessibilityLabel("Penalties \(p)")
                        }
                    }
                    .accessibilityElement(children: .combine)
                    Spacer()
                    PointsView(hud: hud, palette: palette)
                }
                CentrePrompts(model: model, hud: hud, palette: palette, reduceMotion: reduceMotion)
                Spacer()
            }
            // Bottom left, above the steer zone, clear of the car (bottom centre) and the pedals (bottom right).
            VStack {
                Spacer()
                HStack {
                    Speedometer(speed: hud.speedMph, limit: hud.limitMph, over: model.isOverLimit,
                                size: model.tuning.hud.speedReadoutPoints, palette: palette, reduceMotion: reduceMotion)
                        .allowsHitTesting(false)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(.horizontal, model.tuning.controls.pedals.safeAreaInsetPoints / 2)
        .padding(.vertical, 8)
        .allowsHitTesting(true)
        .accessibilityIdentifier("hud")
    }
}

private struct PauseButton: View {
    let model: RunViewModel
    var body: some View {
        Button { model.pause() } label: {
            Image(systemName: "pause.fill").font(.title2).frame(width: 48, height: 48)
                .background(.black.opacity(0.45), in: .circle).foregroundStyle(.white)
        }
        .accessibilityLabel("Pause")
        .accessibilityIdentifier("pauseButton")
    }
}

private struct SkipButton: View {
    let model: RunViewModel
    var body: some View {
        Button("Skip") { model.skipTutorial() }
            .font(.system(size: 17, weight: .semibold, design: .rounded))
            .padding(.horizontal, 14).frame(minHeight: 44)
            .background(.black.opacity(0.45), in: .capsule).foregroundStyle(.white)
            .accessibilityLabel("Skip tutorial")
            .accessibilityIdentifier("skipTutorial")
    }
}

private struct PointsView: View {
    let hud: HUDSnapshot
    let palette: HUDPalette
    var body: some View {
        VStack(alignment: .trailing, spacing: 2) {
            OutlinedText(text: HUDFormatting.points(hud.points), size: 28)
                .accessibilityLabel("Points \(hud.points)")
            if let chain = HUDFormatting.chain(count: hud.chain, multiplier: hud.chainMultiplier) {
                Label { OutlinedText(text: chain, size: 20, colour: Color(palette.good)) }
                    icon: { Image(systemName: "link").foregroundStyle(Color(palette.good)) }
            }
        }
        .accessibilityElement(children: .combine)
        .frame(minWidth: 120, alignment: .trailing)
    }
}

private struct CentrePrompts: View {
    let model: RunViewModel
    let hud: HUDSnapshot
    let palette: HUDPalette
    let reduceMotion: Bool

    var body: some View {
        VStack(spacing: 6) {
            if let cam = hud.camera {
                Banner(icon: "camera.fill", text: HUDFormatting.cameraWarning(cam), colour: Color(palette.warning))
                    .accessibilityIdentifier("cameraWarning")
            }
            if hud.prompts.wrongWay {
                Banner(icon: "arrow.uturn.down", text: "Wrong way! Turn around", colour: Color(palette.warning))
                    .accessibilityIdentifier("wrongWay")
            }
            if hud.prompts.resetOffered {
                Button { model.tapReset() } label: {
                    Label("Reset car", systemImage: "arrow.counterclockwise")
                        .font(.system(size: 20, weight: .bold, design: .rounded))
                        .padding(.horizontal, 18).frame(minHeight: 48)
                        .background(Color(palette.good), in: .capsule).foregroundStyle(.white)
                }
                .accessibilityIdentifier("resetPrompt")
            }
            if let step = model.tutorial.activeStep, !model.isPaused {
                Banner(icon: "hand.point.up.left.fill", text: step.prompt, colour: .white, dark: true)
                    .accessibilityIdentifier("tutorialPrompt")
            }
        }
        .animation(reduceMotion ? nil : .snappy, value: hud.prompts)
    }
}

struct Banner: View {
    var icon: String
    var text: String
    var colour: Color
    var dark = false
    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: icon)
            Text(text)
        }
        .font(.system(size: 20, weight: .bold, design: .rounded))
        .foregroundStyle(dark ? Color.black : Color.white)
        .padding(.horizontal, 16).padding(.vertical, 8)
        .background(dark ? colour.opacity(0.92) : colour.opacity(0.95), in: .capsule)
        .overlay(Capsule().stroke(.black.opacity(0.7), lineWidth: 2))
        .accessibilityElement(children: .combine)
    }
}

/// Speed readout with the UK limit roundel. Over the limit the ring turns amber and striped, a triangle
/// appears and the roundel pulses: never colour alone (hud.json overLimitState).
struct Speedometer: View {
    var speed: Int
    var limit: Int
    var over: Bool
    var size: Double
    var palette: HUDPalette
    var reduceMotion: Bool
    @State private var pulse = false
    @ScaledMetric(relativeTo: .title) private var scale: CGFloat = 1

    var body: some View {
        let dial = size * 2.1 * min(scale, 1.4)
        HStack(spacing: 14) {
            ZStack {
                Circle().fill(.black.opacity(0.55))
                if over {
                    Circle().stroke(Color(palette.warning), style: StrokeStyle(lineWidth: 8, dash: [8, 6]))
                    Circle().stroke(Color(palette.outline), style: StrokeStyle(lineWidth: 8, dash: [6, 8], dashPhase: 7))
                } else {
                    Circle().stroke(Color(palette.good), lineWidth: 6)
                }
                VStack(spacing: -2) {
                    OutlinedText(text: HUDFormatting.speed(speed), size: size)
                    OutlinedText(text: HUDFormatting.speedUnit, size: 17, weight: .semibold)
                }
            }
            .frame(width: dial, height: dial)
            .overlay(alignment: .topTrailing) {
                if over {
                    Image(systemName: "exclamationmark.triangle.fill").font(.title2)
                        .foregroundStyle(Color(palette.warning)).padding(4)
                        .background(.black.opacity(0.7), in: .circle)
                }
            }
            Roundel(limit: limit)
                .scaleEffect(over && pulse ? 1.15 : 1)
        }
        .frame(height: dial)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HUDFormatting.speedAccessibility(speed: speed, limit: limit, over: over))
        .accessibilityIdentifier("speedometer")
        .onChange(of: over) { _, now in updatePulse(now) }
        .onAppear { updatePulse(over) }
    }

    private func updatePulse(_ on: Bool) {
        if on && !reduceMotion { withAnimation(.easeInOut(duration: 0.4).repeatForever(autoreverses: true)) { pulse = true } }
        else { withAnimation(nil) { pulse = false } }
    }
}

/// UK speed-limit roundel: white disc, red ring, black number.
struct Roundel: View {
    var limit: Int
    @ScaledMetric(relativeTo: .title) private var scale: CGFloat = 1
    var body: some View {
        let d = 66 * min(scale, 1.4)
        ZStack {
            Circle().fill(.white)
            Circle().stroke(Color(red: 0.8, green: 0.05, blue: 0.1), lineWidth: 7)
            Text("\(limit)").font(.system(size: 28 * min(scale, 1.4), weight: .heavy, design: .rounded)).foregroundStyle(.black).monospacedDigit()
        }
        .frame(width: d, height: d)
        .shadow(color: .black.opacity(0.4), radius: 2)
    }
}
