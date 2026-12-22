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

/// Geometry shared by the HUD views and their layout tests (T-133). All values in points, HUD area coordinates.
enum HUDLayout {
    /// Top of the message slot: HUD vertical padding (8) plus the slot's top padding under the pause button.
    static let messageSlotTop = 92.0
    /// A two-line banner at 20 pt bold rounded, padding and outline included (rounded up).
    static let twoLineMessageHeight = 72.0
    static let messageSlotMaxWidth = 440.0
    static let gap = 8.0
    /// Shared with the cluster views so the layout maths cannot drift from what is drawn.
    static let dialPerSpeedPoint = 2.1
    static let dialSpacing = 14.0
    static let roundelDiameter = 66.0
    static let gearSide = 48.0
    static let gearAspect = 1.2
    static let clusterRowSpacing = 10.0
    static let clusterStackSpacing = 6.0
    static let maxTypeScale = 1.4
    /// Widest the left cluster gets (speed dial, roundel and gear at the capped 1.4 type scale).
    static func clusterWidth(speedPoints: Double, typeScale: Double = 1.4) -> Double {
        let s = min(typeScale, maxTypeScale)
        return speedPoints * dialPerSpeedPoint * s + dialSpacing + roundelDiameter * s + clusterRowSpacing + gearSide * s
    }
    /// Tallest the cluster gets: drift pill, speed dial, rev bar and the stack spacing.
    static func clusterHeight(speedPoints: Double, typeScale: Double = 1.4) -> Double {
        let s = min(typeScale, maxTypeScale)
        return (20 * s + 12 + 4) + clusterStackSpacing + max(speedPoints * dialPerSpeedPoint * s, gearSide * s * gearAspect) + clusterStackSpacing + 9 * s
    }
    /// Button steering lifts the cluster over the pads, which leaves no vertical room for a two-line message on a
    /// 375 pt screen. The message slot starts to the right of the cluster instead; drag mode keeps it at the left edge.
    static func messageLeadingInset(buttonSteer: Bool, speedPoints: Double, horizontalPadding: Double) -> Double {
        buttonSteer ? clusterWidth(speedPoints: speedPoints) + horizontalPadding + gap : 0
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
            // Message slot: top left under the pause button, away from the road ahead, pedals and the centre banners.
            MessageSlot(model: model, palette: palette, reduceMotion: reduceMotion,
                        leadingInset: HUDLayout.messageLeadingInset(
                            buttonSteer: model.usesSteerButtons, speedPoints: model.tuning.hud.speedReadoutPoints,
                            horizontalPadding: model.tuning.controls.pedals.safeAreaInsetPoints / 2))
            // Bottom left, above the steer zone, clear of the car (bottom centre) and the pedals (bottom right).
            VStack {
                Spacer()
                HStack {
                    VStack(alignment: .leading, spacing: HUDLayout.clusterStackSpacing) {
                        DriftPill(driftScore: hud.driftScore, lastEnd: model.lastDriftEnd, palette: palette, reduceMotion: reduceMotion,
                                  onFlashFinished: { model.driftFlashFinished(serial: $0) })
                        HStack(spacing: HUDLayout.clusterRowSpacing) {
                            Speedometer(speed: hud.speedMph, limit: hud.limitMph, over: model.isOverLimit,
                                        size: model.tuning.hud.speedReadoutPoints, palette: palette, reduceMotion: reduceMotion)
                            GearReadout(gear: hud.gear)
                        }
                        RevBar(fraction: hud.rpmFraction, palette: palette)
                    }
                    .allowsHitTesting(false)
                    Spacer(minLength: 0)
                }
                // Button steering: the LEFT/RIGHT pads own the bottom-left corner, so the cluster stacks above them.
                .padding(.bottom, model.usesSteerButtons
                         ? SteerPadLayout.clusterBottomClearance(pedals: model.tuning.controls.pedals, scale: model.controlScale)
                         : 0)
            }
        }
        .padding(.horizontal, model.tuning.controls.pedals.safeAreaInsetPoints / 2)
        .padding(.vertical, 8)
        .allowsHitTesting(true)
        .accessibilityIdentifier("hud")
    }
}

/// Near miss, crash, wreck and ticket messages. One slot: a new or more important message replaces the old one.
private struct MessageSlot: View {
    let model: RunViewModel
    let palette: HUDPalette
    let reduceMotion: Bool
    var leadingInset = 0.0
    var body: some View {
        VStack(alignment: .leading) {
            if let m = model.message {
                Banner(icon: Self.icon(m.kind), text: m.text,
                       colour: Color(m.kind == .nearMiss ? palette.good : palette.warning))
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: HUDLayout.messageSlotMaxWidth, alignment: .leading)
                    .id(m.serial)
                    .transition(reduceMotion ? .opacity : .move(edge: .leading).combined(with: .opacity))
                    .accessibilityHidden(m.kind == .nearMiss)   // the model announces penalties; near misses would flood VoiceOver
                    .accessibilityIdentifier("feedbackMessage")
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .padding(.top, HUDLayout.messageSlotTop - 8)
        .padding(.leading, leadingInset)
        .animation(reduceMotion ? .easeOut(duration: 0.15) : .snappy(duration: 0.2), value: model.message?.serial)
        .allowsHitTesting(false)
    }
    private static func icon(_ k: FeedbackMessage.Kind) -> String {
        switch k {
        case .nearMiss: "bolt.fill"
        case .crash: "exclamationmark.triangle.fill"
        case .wreck: "burst.fill"
        case .ticket: "camera.fill"
        }
    }
}

/// Chequered banner with the final time, shown for a moment before the results card.
struct FinishBanner: View {
    let result: RunResult
    let reduceMotion: Bool
    @State private var shown = false
    @ScaledMetric(relativeTo: .title) private var titleSize = 22
    @ScaledMetric(relativeTo: .largeTitle) private var timeSize = 44
    private func strip() -> some View {
        Canvas { ctx, size in
            let s: CGFloat = 10
            for row in 0..<Int((size.height / s).rounded(.up)) {
                for col in 0..<Int((size.width / s).rounded(.up)) where (row + col) % 2 == 0 {
                    ctx.fill(Path(CGRect(x: CGFloat(col) * s, y: CGFloat(row) * s, width: s, height: s)), with: .color(.white))
                }
            }
        }
        .frame(height: 10).background(.black)
    }
    var body: some View {
        VStack {
            VStack(spacing: 0) {
                strip()
                VStack(spacing: 2) {
                    Label("Finished!", systemImage: "flag.checkered").font(.system(size: min(titleSize, 34), weight: .heavy, design: .rounded))
                    Text(HUDFormatting.resultTime(result.finalSeconds))
                        .font(.system(size: min(timeSize, 64), weight: .black, design: .rounded)).monospacedDigit()
                        .minimumScaleFactor(0.6).lineLimit(1)
                }
                .foregroundStyle(.white).padding(.horizontal, 28).padding(.vertical, 8)
                strip()
            }
            .frame(maxWidth: 360)
            .background(.black.opacity(0.85))
            .clipShape(.rect(cornerRadius: 12))
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white, lineWidth: 2))
            .offset(y: reduceMotion || shown ? 0 : -140)
            .opacity(shown ? 1 : 0)
            Spacer()
        }
        .padding(.top, 8)
        .onAppear { withAnimation(reduceMotion ? .easeIn(duration: 0.15) : .spring(duration: 0.35, bounce: 0.3)) { shown = true } }
        .accessibilityHidden(true)   // RunViewModel announces "Finished. Time ..." once; no second reading here
        .accessibilityIdentifier("finishBanner")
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
            if let prompt = model.tutorialPrompt, !model.isPaused {
                Banner(icon: "hand.point.up.left.fill", text: prompt, colour: .white, dark: true)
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
        let dial = size * HUDLayout.dialPerSpeedPoint * min(scale, HUDLayout.maxTypeScale)
        HStack(spacing: HUDLayout.dialSpacing) {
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
        let d = HUDLayout.roundelDiameter * min(scale, HUDLayout.maxTypeScale)
        ZStack {
            Circle().fill(.white)
            Circle().stroke(Color(red: 0.8, green: 0.05, blue: 0.1), lineWidth: 7)
            Text("\(limit)").font(.system(size: 28 * min(scale, 1.4), weight: .heavy, design: .rounded)).foregroundStyle(.black).monospacedDigit()
        }
        .frame(width: d, height: d)
        .shadow(color: .black.opacity(0.4), radius: 2)
    }
}

/// Current gear beside the speed: "N", "R" or 1... in a rounded plate.
struct GearReadout: View {
    var gear: Int
    @ScaledMetric(relativeTo: .title) private var scale: CGFloat = 1
    @ScaledMetric(relativeTo: .caption2) private var captionSize: CGFloat = 10
    var body: some View {
        let side = HUDLayout.gearSide * min(scale, HUDLayout.maxTypeScale)
        VStack(spacing: -2) {
            OutlinedText(text: HUDFormatting.gear(gear), size: 30)
            Text("GEAR").font(.system(size: min(captionSize, 14), weight: .semibold, design: .rounded)).foregroundStyle(.white.opacity(0.8))
        }
        .frame(width: side, height: side * HUDLayout.gearAspect)
        .background(.black.opacity(0.55), in: .rect(cornerRadius: 10))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HUDFormatting.gearAccessibility(gear))
        .accessibilityIdentifier("gear")
    }
}

/// Slim rev bar. The last 15% is a permanent red zone; the fill turns to the warning colour inside it, and a
/// tick marks the redline start so the cue is never colour alone. Not animated: it follows rpm every frame.
struct RevBar: View {
    var fraction: Double
    var palette: HUDPalette
    @ScaledMetric(relativeTo: .caption) private var scale: CGFloat = 1
    var body: some View {
        let f = HUDFormatting.clampedRev(fraction)
        let hot = HUDFormatting.isInRedZone(f)
        let start = HUDFormatting.redlineStart
        GeometryReader { geo in
            let w = geo.size.width
            ZStack(alignment: .leading) {
                Capsule().fill(.black.opacity(0.55))
                Capsule().fill(Color(palette.warning).opacity(0.35))
                    .frame(width: w * (1 - start)).offset(x: w * start)
                Capsule().fill(hot ? Color(palette.warning) : Color(palette.good))
                    .frame(width: max(w * f, 0))
                Rectangle().fill(.white.opacity(0.9)).frame(width: 2).offset(x: w * start)
            }
            .clipShape(.capsule)
            .overlay(Capsule().stroke(.black.opacity(0.7), lineWidth: 1.5))
        }
        .frame(width: 200 * min(scale, 1.4), height: 9 * min(scale, 1.4))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(HUDFormatting.revAccessibility(f))
        .accessibilityIdentifier("revBar")
    }
}

/// Drift score pill. Counts up while drifting; on the end it flashes green "+N" (banked) or red "Lost" for about
/// a second. The end comes from the model's forwarded `GameEvent.DriftEnd`, never from points.
struct DriftPill: View {
    enum Flash: Equatable { case banked(Int), lost }
    var driftScore: Int?
    var lastEnd: DriftEndNotice?
    var palette: HUDPalette
    var reduceMotion: Bool
    var onFlashFinished: (Int) -> Void = { _ in }
    @State private var flash: Flash?
    @State private var flashSerial = 0
    @ScaledMetric(relativeTo: .title) private var scale: CGFloat = 1

    var body: some View {
        Group {
            if let score = driftScore {
                pill(icon: "flame.fill", text: HUDFormatting.driftScore(score), colour: .white, fill: .black.opacity(0.6))
                    .accessibilityLabel(HUDFormatting.driftAccessibility(score: score))
            } else if let flash {
                switch flash {
                case .banked(let n):
                    pill(icon: "checkmark.circle.fill", text: HUDFormatting.driftBanked(n), colour: .white, fill: Color(palette.good))
                        .accessibilityLabel(HUDFormatting.driftEndAccessibility(.banked, points: n))
                case .lost:
                    pill(icon: "xmark.circle.fill", text: HUDFormatting.driftLost, colour: .white, fill: Color(palette.warning))
                        .accessibilityLabel(HUDFormatting.driftEndAccessibility(.lost, points: 0))
                }
            }
        }
        .transition(reduceMotion ? .opacity : .scale.combined(with: .opacity))
        .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: driftScore == nil)
        .animation(reduceMotion ? nil : .snappy(duration: 0.18), value: flash)
        .onChange(of: lastEnd) { _, new in showFlash(for: new) }
        .onAppear { if flash == nil, driftScore == nil, lastEnd?.isFresh() == true { showFlash(for: lastEnd) } }
        .task(id: flashSerial) {
            guard flash != nil else { return }
            try? await Task.sleep(for: .seconds(DriftEndNotice.flashSeconds))
            if !Task.isCancelled { flash = nil; if let s = lastEnd?.serial { onFlashFinished(s) } }
        }
    }

    private func showFlash(for notice: DriftEndNotice?) {
        guard let notice else { return }
        flash = notice.end.outcome == .banked ? .banked(notice.end.score.points) : .lost
        flashSerial += 1
    }

    private func pill(icon: String, text: String, colour: Color, fill: Color) -> some View {
        HStack(spacing: 6) {
            Image(systemName: icon)
            Text(text).monospacedDigit().contentTransition(reduceMotion ? .identity : .numericText())
        }
        .font(.system(size: 20 * min(scale, 1.4), weight: .heavy, design: .rounded))
        .foregroundStyle(colour)
        .padding(.horizontal, 14).padding(.vertical, 6)
        .background(fill, in: .capsule)
        .overlay(Capsule().stroke(.black.opacity(0.7), lineWidth: 2))
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier("driftPill")
    }
}
