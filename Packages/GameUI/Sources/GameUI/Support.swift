// Owner: platform-ui-engineer. Settings model and a scripted run session for previews and tests.
import CoreContracts
import Foundation
import GameServices
import GameWorld
import Observation
import os
import SwiftUI

/// Player settings, persisted through the `SaveStore` (the slice uses the in-memory store until T-029/T-031).
@MainActor @Observable
public final class SettingsModel {
    public var values: PlayerSettings { didSet { if values != oldValue { persist() } } }
    public private(set) var tutorialCompleted: Bool
    private let store: any SaveStore
    private let starterCar: CarID
    private let feel: (any FeelPlaying)?
    private var persistTask: Task<Void, Never>?
    private static let log = Logger(subsystem: "GameUI", category: "settings")

    public init(store: any SaveStore, starterCar: CarID = "nippy", feel: (any FeelPlaying)? = nil,
                initial: PlayerSettings = .defaults, tutorialCompleted: Bool = false) {
        self.store = store; self.starterCar = starterCar; self.feel = feel
        self.values = initial; self.tutorialCompleted = tutorialCompleted
        feel?.setHapticsEnabled(initial.hapticsEnabled)
    }

    /// Reads the saved settings. Unknown colour-blind modes fall back to "off".
    public func load(validModes: [String]) async {
        let r = await store.load(starterCar: starterCar)
        var s = r.save.settings
        if !validModes.contains(s.colourBlindMode) { s.colourBlindMode = "off" }
        tutorialCompleted = r.save.tutorialCompleted
        values = s
        feel?.setHapticsEnabled(s.hapticsEnabled)
    }

    isolated deinit { persistTask?.cancel() }

    public func markTutorialCompleted() { guard !tutorialCompleted else { return }; tutorialCompleted = true; persist() }

    /// Effective Reduce Motion: the in-game switch OR the system setting.
    public func reduceMotion(system: Bool) -> Bool { values.reduceMotion || system }

    private func persist() {
        feel?.setHapticsEnabled(values.hapticsEnabled)
        let previous = persistTask
        previous?.cancel()   // a newer snapshot supersedes it; `values` always holds the latest
        let settings = values, done = tutorialCompleted, store = store, car = starterCar
        persistTask = Task {
            await previous?.value
            guard !Task.isCancelled else { return }
            var r = await store.load(starterCar: car)
            r.save.settings = settings; r.save.tutorialCompleted = done
            do { try await store.save(r.save) }
            catch { Self.log.error("Settings save failed: \(String(describing: type(of: error)), privacy: .public)") }
        }
    }
}

/// A scripted `RunSessionDriving` for previews, the slice shell before T-027 lands, and tests.
@MainActor @Observable
public final class PreviewRunSession: RunSessionDriving {
    public var hud: HUDSnapshot
    public var input: PlayerInput = .neutral
    public var isPaused = false
    public var result: RunResult?
    public private(set) var restartCount = 0
    public private(set) var quitCount = 0
    @ObservationIgnored private var observers: [WeakObserver] = []

    public init(hud: HUDSnapshot = .previewRunning, result: RunResult? = nil) { self.hud = hud; self.result = result }

    /// The shell's stand-in session. `-uiScenario speeding|results` (launch argument) picks a fixed state for
    /// screenshots and UI tests; the default is a running HUD.
    public static func fromLaunchArguments(_ args: [String] = ProcessInfo.processInfo.arguments) -> PreviewRunSession {
        #if DEBUG
        let scenario = args.firstIndex(of: "-uiScenario").flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
        switch scenario {
        case "speeding": return PreviewRunSession(hud: .previewSpeeding)
        case "results": return PreviewRunSession(hud: .previewRunning, result: .previewFinished)
        default: break
        }
        #endif
        return PreviewRunSession()
    }

    public func restart() { restartCount += 1; result = nil; isPaused = false; hud = .previewCountdown }
    public func quit() { quitCount += 1 }
    public func addObserver(_ observer: any GameEventObserver) { observers.append(WeakObserver(observer)) }

    /// Plays events to observers like a real frame would.
    public func emit(_ events: [GameEvent]) {
        for o in observers { o.value?.handle(events, hud: hud) }
    }

    private struct WeakObserver { weak var value: (any GameEventObserver)?; init(_ v: any GameEventObserver) { value = v } }
}

extension HUDSnapshot {
    static func make(phase: RunPhase, speedMps: Double, limit: Int, driven: Double, penalties: [Penalty] = [],
                             points: Int, chain: Int, camera: CameraWarning?, prompts: Prompts = .none) -> HUDSnapshot {
        let vehicle = VehicleState(id: .player, kind: .player("nippy"),
                                   pose: Pose(position: Vec3(0, 0, 0), yaw: 0), speedMps: speedMps, steerAngle: 0, lane: nil,
                                   indicator: .none, lights: [], spinning: false, size: Vec3(3.6, 1.7, 1.5))
        let setup = RunSetup(mode: .timeTrial, sections: ["r1s1"], car: "nippy", ranked: false, seed: 1,
                             gameClock: GameClock(weekday: 3, secondsSinceMidnight: 36000))
        let state = RunState(
            setup: setup, tick: 0, phase: phase, drivenSeconds: driven, player: vehicle, vehicles: [],
            route: RouteProgress(distanceAlongMetres: 420, totalMetres: 1800, speedLimitMph: limit, onSideRoad: false,
                                 wrongWay: prompts.wrongWay, nextCamera: camera),
            score: ScoreState(points: points, chain: chain, chainMultiplier: 1 + Double(chain) * 0.5, chainSecondsLeft: 3,
                              nearMisses: chain, cleanStretchMetres: 0, boostMeter: 0),
            penalties: penalties, signals: [], pursuit: nil, prompts: prompts)
        return HUDSnapshot(state: state, mphPerMps: 2.23694)
    }

    public static let previewCountdown = make(phase: .countdown(secondsLeft: 2.4), speedMps: 0, limit: 50, driven: 0,
                                              points: 0, chain: 0, camera: nil)
    public static let previewRunning = make(
        phase: .running, speedMps: 20, limit: 50, driven: 47.3,
        penalties: [Penalty(reason: .crash, atTick: 100, timeSeconds: 2, coinFine: 0)],
        points: 12_450, chain: 3, camera: CameraWarning(camera: "r1s1_cam1", type: .fixedSpeed, distanceMetres: 184, limitMph: 50))
    public static let previewSpeeding = make(
        phase: .running, speedMps: 29, limit: 50, driven: 61.0, points: 15_200, chain: 5,
        camera: CameraWarning(camera: "r1s1_cam1", type: .fixedSpeed, distanceMetres: 96, limitMph: 50),
        prompts: Prompts(wrongWay: false, resetOffered: true))
}

extension RunResult {
    public static let previewFinished = RunResult(
        setup: RunSetup(mode: .timeTrial, sections: ["r1s1"], car: "nippy", ranked: false, seed: 1,
                        gameClock: GameClock(weekday: 3, secondsSinceMidnight: 36000)),
        outcome: .finished, drivenSeconds: 141.37, finalSeconds: 145.37,
        penalties: [Penalty(reason: .crash, atTick: 900, timeSeconds: 2, coinFine: 0),
                    Penalty(reason: .ticket("r1s1_cam1", .speeding), atTick: 1500, timeSeconds: 2, coinFine: 50)],
        points: 18_240, coinsEarned: 420, xpEarned: 180, medal: .silver,
        stats: RunStats(metresDriven: 1800, nearMisses: 9, longestChain: 5, crashes: 1, tickets: 1))
}
