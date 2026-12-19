// Owner: platform-ui-engineer. The app shell: loads tuning (fail closed), then run <-> menu.
import CoreContracts
import GameWorld
import SwiftUI

public struct RootView: View {
    private let services: AppServices
    @State private var shell: Shell?
    @State private var loadError: String?
    @State private var credits = CreditsModel()
    @State private var splashDone = false

    public init(services: AppServices) { self.services = services }

    public var body: some View {
        Group {
            if !splashDone {
                CreditsSplash(model: credits) { splashDone = true }.task { await credits.load() }
            } else if let shell {
                ShellView(shell: shell, services: services)
            } else if let loadError {
                Text("Could not load game data.\n\(loadError)").multilineTextAlignment(.center).padding()
                    .accessibilityIdentifier("loadError")
            } else {
                ProgressView()
            }
        }
        .task { await load() }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
    }

    private func load() async {
        do {
            let tuning = try services.loadTuning()
            let settings = SettingsModel(store: services.saves, feel: services.feel)
            await settings.load(validModes: tuning.hud.colourBlindModes)
            shell = Shell(tuning: tuning, settings: settings)
        } catch {
            loadError = String(describing: error)
        }
    }
}

@MainActor @Observable
final class Shell {
    enum Screen { case run, menu }
    let tuning: UITuning
    let settings: SettingsModel
    var screen: Screen = .run
    var run: RunViewModel?
    init(tuning: UITuning, settings: SettingsModel) { self.tuning = tuning; self.settings = settings }
}

private struct ShellView: View {
    let shell: Shell
    let services: AppServices
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            if shell.screen == .run, let run = shell.run {
                GameView(model: run, onExit: { shell.screen = .menu; shell.run = nil })
            } else {
                MenuView(settings: shell.settings, tuning: shell.tuning) { start() }
            }
        }
        .task { if shell.run == nil && shell.screen == .run { start() } }  // first launch goes straight into the run
        .onChange(of: scenePhase) { _, phase in
            if phase != .active, shell.tuning.hud.pauseAutoOnBackground { shell.run?.pause() }
        }
    }

    private func start() {
        let session = services.makeSession()
        shell.run = RunViewModel(session: session, tuning: shell.tuning, settings: shell.settings,
                                 tutorialEnabled: !shell.settings.tutorialCompleted)
        shell.screen = .run
    }
}

/// HUD, controls and overlays over the 3D world.
struct GameView: View {
    let model: RunViewModel
    var onExit: () -> Void

    var body: some View {
        ZStack {
            GameWorldView()
            ControlsView(model: model)
            HUDView(model: model)
            BuildLabel()
            CountdownView(model: model)
            if model.isPaused && model.result == nil { PauseView(model: model) }
            if let result = model.result, result.outcome != .quit {
                ResultsView(result: result, palette: model.palette, onNext: onExit) { model.restart() }
            }
        }
        .task { await frameLoop() }
        .onChange(of: model.result) { _, r in if r?.outcome == .quit { onExit() } }
    }

    /// Samples touches into the session about every display frame. Cancelled with the view.
    private func frameLoop() async {
        let clock = ContinuousClock()
        var last = clock.now
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(8))
            let now = clock.now
            let dt = (now - last) / .seconds(1)
            last = now
            model.frame(dt: dt)
        }
    }
}

/// Working title as an internal build label only (not cleared for public use). Also the launch smoke test's anchor.
private struct BuildLabel: View {
    var body: some View {
        VStack { Spacer(); HStack {
            Text("Slip Away · internal build").font(.caption2).foregroundStyle(.white.opacity(0.55))
                .padding(.leading, 12).padding(.bottom, 2).accessibilityIdentifier("rootTitle")
            Spacer()
        } }
        .allowsHitTesting(false)
    }
}
