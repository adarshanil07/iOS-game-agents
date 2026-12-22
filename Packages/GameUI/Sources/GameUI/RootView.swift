// Owner: platform-ui-engineer. The app shell: loads tuning and the save (fail closed), then menu <-> run.
import CoreContracts
import GameCore
import GameServices
import GameWorld
import os
import SwiftUI

public struct RootView: View {
    private let services: AppServices
    @State private var shell: Shell?
    @State private var loadError: String?
    @State private var credits = CreditsModel()
    @State private var splashDone = false
    @State private var attempt = 0

    public init(services: AppServices) { self.services = services }

    public var body: some View {
        Group {
            if !splashDone {
                CreditsSplash(model: credits) { splashDone = true }.task { await credits.load() }
            } else if let shell {
                ShellView(shell: shell)
            } else if let loadError {
                MessageScreen(title: "Could not load the game", message: loadError, id: "loadError",
                              primary: MessageAction("Try again", id: "retry") { self.loadError = nil; attempt += 1 })
            } else {
                ProgressView().accessibilityLabel("Loading").accessibilityIdentifier("loading")
            }
        }
        .task(id: attempt) { await load() }
        .statusBarHidden()
        .persistentSystemOverlays(.hidden)
        .preferredColorScheme(.dark)
    }

    private func load() async {
        guard shell == nil else { return }
        do {
            let config = try services.loadConfig()
            let store = try services.makeSaveStore(try config.saveLimits())
            let owner = SaveOwner(store: store, starterCar: config.sliceCar)
            let feel = services.makeFeel(config.feel, 1 / config.core.world.mphToMps)
            feel?.warmUp()
            let settings = SettingsModel(owner: owner, feel: feel)
            await settings.load(validModes: config.ui.hud.colourBlindModes)
            shell = Shell(config: config, settings: settings, services: services, feel: feel)
        } catch {
            loadError = Self.describe(error)
        }
    }

    static func describe(_ error: any Error) -> String { String(describing: error) }
}

/// Which screen is up, and the run that goes with it. All run lifecycle decisions live here.
@MainActor @Observable
final class Shell {
    enum Screen: Equatable { case menu, loading, run, failure(Failure) }
    struct Failure: Equatable {
        var title: String
        var detail: String
        /// Whether "Try again" makes sense (a load failed) or only the way back does (a restart failed).
        var canRetry: Bool
    }

    let config: GameConfig
    let settings: SettingsModel
    let feel: (any FeelPlaying)?
    private let services: AppServices
    private(set) var screen: Screen = .menu
    private(set) var run: RunViewModel?
    @ObservationIgnored private var loadTask: Task<Void, Never>?
    @ObservationIgnored private var started = false
    /// Mirrors the scene phase (set by `ShellView`). A run that finishes loading while this is false starts paused.
    @ObservationIgnored var sceneIsActive = true
    private static let log = Logger(subsystem: "GameUI", category: "shell")

    var ui: UITuning { config.ui }

    init(config: GameConfig, settings: SettingsModel, services: AppServices, feel: (any FeelPlaying)?) {
        self.config = config; self.settings = settings; self.services = services; self.feel = feel
    }

    /// First launch goes straight into the run with the tutorial; later launches show the menu. Once only.
    func begin() {
        guard !started else { return }
        started = true
        if !settings.tutorialCompleted, config.ui.tutorial.firstLaunchGoesStraightToRun { startRun() }
    }

    /// Builds a new session (a Time Trial attempt gets a fresh van seed, D-P10). The tutorial flag is read once, here.
    func startRun() {
        loadTask?.cancel()
        run?.leave()
        run = nil
        screen = .loading
        let firstRun = !settings.tutorialCompleted
        let reduce = settings.values.reduceMotion
        loadTask = Task { [weak self] in
            guard let self else { return }
            do {
                let setup = try config.timeTrialSetup(vanSeed: UInt64.random(in: .min ... .max))
                let session = try await services.makeSession(SessionRequest(setup: setup, firstRun: firstRun, reduceMotion: reduce))
                try Task.checkCancellation()
                run = RunViewModel(session: session, tuning: config.ui, settings: settings, tutorialEnabled: firstRun,
                                   core: config.core, feel: feel, firstRun: firstRun)
                screen = .run
                if !sceneIsActive { appBecameInactive() }   // loaded in the background: wait paused, silent
            } catch {
                if Task.isCancelled || error is CancellationError { return }
                Self.log.error("Run load failed: \(String(describing: type(of: error)), privacy: .public)")
                screen = .failure(Failure(title: "Could not start the run", detail: RootView.describe(error), canRetry: true))
            }
        }
    }

    /// Pause-menu Restart. The first-run tutorial restarts the same run (same van spot); everything else is a new attempt.
    func restartRun() {
        guard let run else { startRun(); return }
        if run.firstRun, !settings.tutorialCompleted {
            if !run.restartSameRun() {
                Self.log.error("Run restart failed: \(String(describing: run.session.restartError.map { type(of: $0) }), privacy: .public)")
                self.run?.leave()
                screen = .failure(Failure(title: "Could not restart this run", detail: "Go back to the menu and start again.",
                                          canRetry: false))
            }
        } else {
            startRun()
        }
    }

    func goToMenu() {
        loadTask?.cancel()
        run?.leave()
        run = nil
        screen = .menu
    }

    /// The app is no longer active: pause, and silence everything.
    func appBecameInactive() {
        if config.ui.hud.pauseAutoOnBackground { run?.pause() }
        feel?.stopAll()
    }
}

private struct ShellView: View {
    let shell: Shell
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        ZStack {
            switch shell.screen {
            case .menu:
                MenuView(settings: shell.settings, tuning: shell.ui, owner: shell.settings.owner,
                         section: GameConfig.sliceSection) { shell.startRun() }
            case .loading:
                LoadingRunView { shell.goToMenu() }
            case .run:
                if let run = shell.run {
                    GameView(model: run, onExit: { shell.goToMenu() }, onRestart: { shell.restartRun() },
                             onAgain: { shell.startRun() })
                }
            case .failure(let failure):
                MessageScreen(title: failure.title, message: failure.detail, id: "runFailure",
                              primary: failure.canRetry ? MessageAction("Try again", id: "retry") { shell.startRun() } : nil,
                              secondary: MessageAction("Back to menu", id: "backToMenu") { shell.goToMenu() })
            }
        }
        .environment(\.steeringOptions, shell.config.steering)
        .task { shell.sceneIsActive = scenePhase == .active; shell.begin() }
        .onChange(of: scenePhase) { _, phase in
            shell.sceneIsActive = phase == .active
            if phase != .active { shell.appBecameInactive() }
        }
    }
}

/// HUD, controls and overlays over the 3D world.
struct GameView: View {
    let model: RunViewModel
    var onExit: () -> Void
    var onRestart: () -> Void
    var onAgain: () -> Void
    @Environment(\.accessibilityReduceMotion) private var systemReduceMotion

    var body: some View {
        ZStack {
            if let session = model.session as? RunSession {
                RunWorldView(session: session, reduceMotion: model.settings.values.reduceMotion)
            } else {
                Color.black.ignoresSafeArea()   // scripted preview sessions have no 3D scene
            }
            // Run-only controls leave the tree once the run has ended, so they cannot show through the results
            // panel and VoiceOver cannot reach them.
            if model.result == nil {
                ControlsView(model: model)
                HUDView(model: model)
                CountdownView(model: model)
            }
            BuildLabel()
            if model.isPaused && model.result == nil { PauseView(model: model, onRestart: onRestart) }
            if let result = model.result, model.showsFinishBanner {
                FinishBanner(result: result, reduceMotion: model.settings.reduceMotion(system: systemReduceMotion))
                    .contentShape(.rect).onTapGesture { model.endFinishBanner() }
            }
            if let result = model.result, model.showsResults {
                ResultsView(result: result, summary: model.summary, palette: model.palette,
                            reduceMotion: model.settings.reduceMotion(system: systemReduceMotion), onNext: onExit, onAgain: onAgain)
            }
        }
        .task { await frameLoop() }
        .onChange(of: systemReduceMotion, initial: true) { _, on in model.setSystemReduceMotion(on) }
        .onChange(of: model.settings.values.graphicsQuality) { _, _ in model.refreshQuality() }
        .onChange(of: model.settings.values.reduceMotion) { _, _ in model.refreshQuality() }
        .task(id: model.showsFinishBanner) {
            guard model.showsFinishBanner else { return }
            if model.holdsOverlays { return }   // screenshots: keep the banner up
            try? await Task.sleep(for: .seconds(model.tuning.feel.finishBannerSeconds))
            if !Task.isCancelled { model.endFinishBanner() }
        }
        .onChange(of: model.result) { _, r in if r?.outcome == .quit { onExit() } }
        .onDisappear { model.leave() }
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

/// Shown while a run loads. Cancel goes back to the menu.
private struct LoadingRunView: View {
    var onCancel: () -> Void
    var body: some View {
        ZStack {
            LinearGradient(colors: [.indigo, .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            VStack(spacing: 20) {
                ProgressView().controlSize(.large).tint(.white)
                Text("Getting the car ready").font(.title3.weight(.semibold)).foregroundStyle(.white)
                Button("Cancel", action: onCancel).buttonStyle(.bordered).accessibilityIdentifier("cancelLoad")
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("loadingRun")
    }
}

struct MessageAction {
    var title: String
    var id: String
    var run: () -> Void
    init(_ title: String, id: String, run: @escaping () -> Void) { self.title = title; self.id = id; self.run = run }
}

/// A message with one or two ways forward. Used for every load and restart failure, so nothing fails silently.
struct MessageScreen: View {
    var title: String
    var message: String
    var id: String
    var primary: MessageAction?
    var secondary: MessageAction?

    var body: some View {
        ZStack {
            LinearGradient(colors: [.indigo, .black], startPoint: .top, endPoint: .bottom).ignoresSafeArea()
            ScrollView {
                VStack(spacing: 16) {
                    Image(systemName: "exclamationmark.triangle.fill").font(.largeTitle).foregroundStyle(.yellow)
                        .accessibilityHidden(true)
                    Text(title).font(.title2.bold()).multilineTextAlignment(.center)
                    Text(message).font(.footnote).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
                    if let primary {
                        Button(primary.title, action: primary.run).buttonStyle(.borderedProminent).controlSize(.large)
                            .accessibilityIdentifier(primary.id)
                    }
                    if let secondary {
                        Button(secondary.title, action: secondary.run).buttonStyle(.bordered).controlSize(.large)
                            .accessibilityIdentifier(secondary.id)
                    }
                }
                .foregroundStyle(.white)
                .padding(24).frame(maxWidth: 480).frame(maxWidth: .infinity)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(id)
    }
}

#if DEBUG
/// Working title as an internal build label only. DEBUG builds only (not cleared for public use); it is
/// also the launch smoke test's anchor.
private struct BuildLabel: View {
    var body: some View {
        VStack { HStack {
            Text("Slip Away · internal build").font(.caption2).foregroundStyle(.white.opacity(0.55))
                .padding(.leading, 12).padding(.top, 70).accessibilityIdentifier("rootTitle")
            Spacer()
        }; Spacer() }
        .allowsHitTesting(false)
    }
}
#else
private struct BuildLabel: View { var body: some View { EmptyView() } }
#endif
