// Owner: platform-ui-engineer. Drag-steer zone (left half) and GAS / BRAKE pedals (bottom right).
import CoreContracts
import SwiftUI
#if canImport(CoreMotion) && os(iOS)
import CoreMotion
#endif
#if canImport(UIKit)
import UIKit
#endif

/// Shared geometry for the button-steering pads so the HUD cluster can sit above them (T-132).
enum SteerPadLayout {
    static func padDiameter(pedals: ControlsTuning.Pedals, scale: Double) -> Double {
        max(pedals.brakeDiameterPoints * scale, pedals.minHitTargetPoints)
    }
    static func bottomPadding(pedals: ControlsTuning.Pedals) -> Double { pedals.safeAreaInsetPoints / 2 }
    static func leadingPadding(pedals: ControlsTuning.Pedals) -> Double { pedals.safeAreaInsetPoints }
    static let padSpacing = 16.0
    /// Height from the bottom of the HUD area that the pads (plus their bottom padding and a gap) occupy.
    static func clusterBottomClearance(pedals: ControlsTuning.Pedals, scale: Double) -> Double {
        padDiameter(pedals: pedals, scale: scale) + bottomPadding(pedals: pedals) + 8
    }
}

struct ControlsView: View {
    let model: RunViewModel
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.steeringOptions) private var steeringOptions
    /// Replaced in tests and previews; the real sensor on device.
    var motion: any MotionSource = CoreMotionSource()
    /// Tilt drives steering only while a run is live: scheme is tilt, not paused, not over, app in the foreground.
    private var tiltActive: Bool {
        model.steeringScheme == "tilt" && motion.isAvailable && !model.isPaused && model.result == nil
            && scenePhase == .active
    }

    var body: some View {
        let pedals = model.tuning.controls.pedals
        let scale = model.controlScale
        let inset = pedals.safeAreaInsetPoints
        let highlight = model.tutorial.highlight
        let reduceMotion = model.settings.reduceMotion(system: systemReduceMotion)
        GeometryReader { geo in
            ZStack(alignment: .bottomTrailing) {
                if model.usesSteerButtons {
                    HStack(spacing: SteerPadLayout.padSpacing) {
                        SteerButton(title: "LEFT", icon: "arrow.left.circle.fill", direction: -1,
                                    diameter: SteerPadLayout.padDiameter(pedals: pedals, scale: scale),
                                    isPaused: model.isPaused, id: "steerLeft") { model.steerButton($0, held: $1) }
                        SteerButton(title: "RIGHT", icon: "arrow.right.circle.fill", direction: 1,
                                    diameter: SteerPadLayout.padDiameter(pedals: pedals, scale: scale),
                                    isPaused: model.isPaused, id: "steerRight") { model.steerButton($0, held: $1) }
                    }
                    .padding(.leading, SteerPadLayout.leadingPadding(pedals: pedals))
                    .padding(.bottom, SteerPadLayout.bottomPadding(pedals: pedals))
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                } else {
                    HStack(spacing: 0) {
                        Color.clear
                            .frame(width: geo.size.width / 2)
                            .contentShape(.rect)
                            .overlay { if highlight == "steerZone" { SteerHint(reduceMotion: reduceMotion) } }
                            .gesture(
                                DragGesture(minimumDistance: 0)
                                    .onChanged { if !tiltIsSteering { model.drag($0.translation.width) } }
                                    .onEnded { _ in if !tiltIsSteering { model.endDrag() } }
                            )
                            .accessibilityElement()
                            .accessibilityLabel(tiltIsSteering ? "Steering by tilt" : "Steering area")
                            .accessibilityHint(tiltIsSteering
                                ? "Tilt the phone like a wheel. Swipe up or down to steer instead."
                                : "Swipe up or down to steer right or left. Centre releases the wheel.")
                            .accessibilityValue(["Left", "Centre", "Right"][model.accessibilitySteer + 1])
                            .accessibilityAdjustableAction { direction in
                                switch direction {
                                case .increment: model.stepAccessibilitySteer(by: 1)
                                case .decrement: model.stepAccessibilitySteer(by: -1)
                                @unknown default: break
                                }
                            }
                            .accessibilityAction(named: "Centre") { model.setAccessibilitySteer(0) }
                            .accessibilityIdentifier("steerZone")
                        Spacer(minLength: 0)
                    }
                }
                HStack(alignment: .bottom, spacing: 16) {
                    Pedal(title: "BRAKE", icon: "chevron.down.circle.fill",
                          diameter: max(pedals.brakeDiameterPoints * scale, pedals.minHitTargetPoints),
                          tint: .red, highlighted: highlight == "brakePedal", reduceMotion: reduceMotion,
                          isPaused: model.isPaused, id: "brakePedal") { model.brake($0) }
                    Pedal(title: "GAS", icon: "chevron.up.circle.fill",
                          diameter: max(pedals.gasDiameterPoints * scale, pedals.minHitTargetPoints),
                          tint: Color(model.palette.good), highlighted: highlight == "gasPedal",
                          reduceMotion: reduceMotion, isPaused: model.isPaused, id: "gasPedal") { model.gas($0) }
                }
                .padding(.trailing, inset)
                .padding(.bottom, inset / 2)
            }
        }
        .accessibilityIdentifier("controls")
        .task(id: tiltActive) { await runTilt() }
    }

    /// The tilt tuning from controls.json (via the environment) as a steering config.
    nonisolated static func tiltConfig(_ t: SteeringOptions.Tilt, sensitivity: Double) -> TiltSteering.Config {
        .init(fullLockDegrees: t.fullLockRollDegrees, deadZoneDegrees: t.deadZoneDegrees,
              smoothingSeconds: t.smoothingSeconds, sensitivity: sensitivity)
    }

    private var tiltIsSteering: Bool { model.steeringScheme == "tilt" && motion.isAvailable }

    /// Reads motion while `tiltActive`; cancelled (and the sensor stopped) when it turns false or the view goes.
    private func runTilt() async {
        guard tiltActive else { return }
        var tilt = TiltSteering(config: Self.tiltConfig(steeringOptions.tilt,
                                                        sensitivity: model.settings.values.steeringPreset.sensitivity))
        let drag = InputProcessor.Config(model.tuning.controls, autoThrottle: false,
                                         sensitivity: model.settings.values.steeringPreset.sensitivity)
        for await sample in motion.samples() {
            if Task.isCancelled { break }
            let steer = tilt.update(sample, orientation: CoreMotionSource.interfaceOrientation())
            // `steer` already includes sensitivity; the inverse undoes the processor's own sensitivity step.
            model.drag(InputProcessor.dragPoints(forSteer: steer, config: drag))
        }
        model.endDrag()
    }
}

/// The device's motion sensors. Real only on an iPhone or iPad; elsewhere `isAvailable` is false and tilt plays as
/// drag. Core Motion device motion needs no permission and no Info.plist key (only raw sensor APIs behind the
/// Motion and Fitness prompt do, and this does not use them).
struct CoreMotionSource: MotionSource {
    static var deviceHasMotion: Bool {
        #if canImport(CoreMotion) && os(iOS)
        ManagerBox.shared.m.isDeviceMotionAvailable
        #else
        false
        #endif
    }
    var isAvailable: Bool { Self.deviceHasMotion }

    @MainActor static func interfaceOrientation() -> TiltOrientation {
        #if canImport(UIKit) && os(iOS)
        let scene = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.first
        switch scene?.effectiveGeometry.interfaceOrientation {
        case .landscapeLeft: return .landscapeLeft
        case .landscapeRight: return .landscapeRight
        default: return .portrait
        }
        #else
        .portrait
        #endif
    }

    #if canImport(CoreMotion) && os(iOS)
    /// CMMotionManager is thread-safe for start/stop but not marked Sendable; only start and stop are called from the
    /// stream's termination handler.
    /// Apple advises one manager per app, so it is a cached static.
    private final class ManagerBox: @unchecked Sendable {
        static let shared = ManagerBox()
        let m = CMMotionManager()
    }
    #endif

    func samples() -> AsyncStream<MotionSample> {
        #if canImport(CoreMotion) && os(iOS)
        AsyncStream { continuation in
            let manager = ManagerBox.shared
            guard manager.m.isDeviceMotionAvailable else { continuation.finish(); return }
            continuation.onTermination = { _ in manager.m.stopDeviceMotionUpdates() }
            manager.m.deviceMotionUpdateInterval = 1.0 / 60.0
            manager.m.startDeviceMotionUpdates(to: OperationQueue()) { motion, _ in
                guard let m = motion else { return }
                continuation.yield(MotionSample(gravityX: m.gravity.x, gravityY: m.gravity.y, gravityZ: m.gravity.z,
                                                timestamp: m.timestamp))
            }
        }
        #else
        AsyncStream { $0.finish() }
        #endif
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

/// The hold state of one pedal. Touch and the accessibility activation both go through it.
struct PedalHold: Equatable {
    private(set) var held = false
    /// Returns the new value when it changed, nil when nothing changed.
    mutating func set(_ now: Bool) -> Bool? {
        guard now != held else { return nil }
        held = now
        return now
    }
    /// VoiceOver / Switch Control activation: flips the hold.
    mutating func toggle() -> Bool? { set(!held) }
}

/// A held steering button (button scheme). Releases when the run pauses.
struct SteerButton: View {
    var title: String
    var icon: String
    var direction: Int
    var diameter: Double
    var isPaused = false
    var id: String
    var onSteer: (Int, Bool) -> Void
    @State private var hold = PedalHold()
    @ScaledMetric(relativeTo: .title) private var textScale: CGFloat = 1

    private func setHeld(_ now: Bool) {
        if let changed = hold.set(now) { onSteer(direction, changed) }
    }

    var body: some View {
        ZStack {
            Circle().fill(Color.blue.opacity(hold.held ? 1 : 0.7))
            Circle().stroke(.white.opacity(0.9), lineWidth: 3)
            VStack(spacing: 0) {
                Image(systemName: icon).font(.system(size: diameter * 0.32, weight: .bold))
                Text(title).font(.system(size: max(17, diameter * 0.15) * min(textScale, 1.3), weight: .heavy, design: .rounded))
            }
            .foregroundStyle(.white)
        }
        .frame(width: diameter, height: diameter)
        .scaleEffect(hold.held ? 0.94 : 1)
        .contentShape(.circle)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in setHeld(true) }
                .onEnded { _ in setHeld(false) }
        )
        .accessibilityElement()
        .accessibilityLabel(direction < 0 ? "Steer left" : "Steer right")
        .accessibilityHint("Hold to steer \(direction < 0 ? "left" : "right")")
        .accessibilityValue(hold.held ? "Held" : "Released")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if let changed = hold.toggle() { onSteer(direction, changed) } }
        .accessibilityIdentifier(id)
        // Keep this coupling: model.pause() releases the processor and the held flags, and this clears the visual state.
        .onChange(of: isPaused) { _, paused in if paused { _ = hold.set(false) } }
    }
}

struct Pedal: View {
    var title: String
    var icon: String
    var diameter: Double
    var tint: Color
    var highlighted: Bool
    var reduceMotion: Bool
    var isPaused = false
    var id: String
    var onHold: (Bool) -> Void
    @State private var hold = PedalHold()
    private var held: Bool { hold.held }
    @ScaledMetric(relativeTo: .title) private var textScale: CGFloat = 1
    @State private var pulse = false

    private func setHeld(_ now: Bool) {
        if let changed = hold.set(now) { onHold(changed) }
    }

    var body: some View {
        ZStack {
            Circle().fill(tint.opacity(held ? 1 : 0.7))
            Circle().stroke(.white.opacity(0.9), lineWidth: highlighted ? 6 : 3)
            VStack(spacing: 0) {
                Image(systemName: icon).font(.system(size: diameter * 0.32, weight: .bold))
                Text(title).font(.system(size: max(17, diameter * 0.17) * min(textScale, 1.3), weight: .heavy, design: .rounded))
            }
            .foregroundStyle(.white)
        }
        .frame(width: diameter, height: diameter)
        .scaleEffect(held ? 0.94 : (highlighted && pulse ? 1.1 : 1))
        .contentShape(.circle)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in setHeld(true) }
                .onEnded { _ in setHeld(false) }
        )
        .accessibilityElement()
        .accessibilityLabel(title == "GAS" ? "Gas pedal" : "Brake pedal")
        .accessibilityHint("Hold to \(title == "GAS" ? "accelerate" : "brake")")
        .accessibilityValue(held ? "Held" : "Released")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { if let changed = hold.toggle() { onHold(changed) } }   // VoiceOver / Switch Control: activate toggles the hold
        .accessibilityIdentifier(id)
        // Keep this coupling: model.pause() releases the processor and the held flags, and this clears the visual state.
        .onChange(of: isPaused) { _, paused in if paused { _ = hold.set(false) } }  // model already released the input
        .onChange(of: highlighted) { _, now in
            if now && !reduceMotion { withAnimation(.easeInOut(duration: 0.6).repeatForever()) { pulse = true } }
            else { withAnimation(nil) { pulse = false } }
        }
        .onAppear {
            if highlighted && !reduceMotion { withAnimation(.easeInOut(duration: 0.6).repeatForever()) { pulse = true } }
        }
    }
}
