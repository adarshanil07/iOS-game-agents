// Owner: gameplay-engineer. DEBUG-only launch modes for screenshots and perf runs; not part of the shipping flow.
//   -worldPreview YES [-worldPreviewPreset "Charlie Brown's"] [-worldPreviewHideUI YES]   static route, free camera
//   -worldDrive YES                                                                       real run with a lane-following bot
//   -worldFullscreen YES                                                                  host either above in a window over the app UI
import CoreContracts
import Foundation
import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

#if DEBUG
enum DebugLaunch {
    static var defaults: UserDefaults { .standard }
    static var drive: Bool { defaults.bool(forKey: "worldDrive") }
    static var preview: Bool { defaults.bool(forKey: "worldPreview") }
    static var fullscreen: Bool { defaults.bool(forKey: "worldFullscreen") }

    /// With `-worldPreview YES -worldFullscreen YES` the app never mounts `GameWorldView`, so the first real run view
    /// calls this to put the static preview in a window above the app (HUD hidden by `-worldPreviewHideUI`).
    @MainActor
    static func presentPreviewIfRequested() {
        #if canImport(UIKit)
        guard preview, fullscreen, let dir = Bundle.main.url(forResource: "routes", withExtension: nil) else { return }
        DebugFullscreenWindow.present(WorldPreviewView(routeSource: .directory(dir), initialPreset: defaults.string(forKey: "worldPreviewPreset")))
        #endif
    }
}

/// A real `RunSession` on r1s1 driven by the DEBUG autopilot, with a frame-time label.
struct DriveDebugView: View {
    @State private var session: RunSession?
    @State private var failure = ""

    var body: some View {
        ZStack(alignment: .topLeading) {
            if let session {
                RunWorldView(session: session)
                VStack(alignment: .leading) {
                    if !DebugLaunch.defaults.bool(forKey: "worldPreviewHideUI") {
                        Text(session.debugStats).font(.caption.monospaced())
                        DynamicsOverlay(dynamics: session.state.player.dynamics)
                        Text("\(session.hud.speedMph) mph  \(Int(session.hud.routeFraction * 100))%").font(.caption.monospaced())
                    }
                }
                .padding(8).foregroundStyle(.white).shadow(radius: 2)
            } else {
                Color.black.ignoresSafeArea()
                Text(failure.isEmpty ? "Loading..." : failure).foregroundStyle(.white).padding()
            }
        }
        .task {
            do {
                let sources = try RunSession.bundledSources()
                let setup = RunSetup(mode: .freeRoam, sections: [SectionID("r1s1")], car: CarID("nippy"), ranked: false,
                                     seed: 1_406_001, gameClock: GameClock(weekday: 2, secondsSinceMidnight: 12 * 3600))
                let s = try await RunSession.load(setup: setup, tuningSource: sources.tuning, routeSource: sources.routes)
                s.autopilot = true
                session = s
            } catch {
                failure = "Failed: \(error)"
            }
        }
    }
}

#if canImport(UIKit)
/// Hosts a SwiftUI view in its own window above the app's (so RootView's HUD cannot cover a screenshot).
@MainActor
enum DebugFullscreenWindow {
    private static var window: UIWindow?

    static func present<V: View>(_ view: V) {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first else { return }
        let w = UIWindow(windowScene: scene)
        w.windowLevel = .alert + 1
        w.rootViewController = UIHostingController(rootView: view)
        w.isHidden = false
        window = w
    }
}
#endif
#endif
