// Owner: platform-ui-engineer. Starter from T-003; wired for the slice in T-031.
import CoreContracts
import Foundation
import GameServices
import GameWorld

/// What a run needs to start.
public struct SessionRequest: Sendable {
    public var setup: RunSetup
    /// True for the first-launch run with the tutorial (the van sits at the first-run candidate).
    public var firstRun: Bool
    /// The in-game Reduce Motion switch; the session ORs it with the system setting.
    public var reduceMotion: Bool
    public init(setup: RunSetup, firstRun: Bool, reduceMotion: Bool) {
        self.setup = setup; self.firstRun = firstRun; self.reduceMotion = reduceMotion
    }
}

/// Everything the UI needs, built once in the App target's composition root and passed down.
@MainActor
public struct AppServices {
    public let flags: FeatureFlags
    /// Builds the save store once the limits (from tuning) are known. Throws if the store cannot be created.
    public let makeSaveStore: @MainActor (SaveLimits) throws -> any SaveStore
    public let ads: any AdProvider
    public let leaderboards: any LeaderboardService
    public let age: any AgeAssuranceService
    /// Builds haptics and audio from the feel tuning and the mph per m/s factor. Nil result: no feedback.
    public let makeFeel: @MainActor (FeelTuning, Double) -> (any FeelPlaying)?
    /// Loads and builds a run. Throws a clear error when anything is missing or fails.
    public let makeSession: @MainActor (SessionRequest) async throws -> any RunSessionDriving
    /// Where `data/tuning` is read from; the app bundle's `tuning/` folder by default.
    public let loadConfig: @MainActor () throws -> GameConfig

    public init(flags: FeatureFlags,
                makeSaveStore: @escaping @MainActor (SaveLimits) throws -> any SaveStore,
                ads: any AdProvider, leaderboards: any LeaderboardService, age: any AgeAssuranceService,
                makeFeel: @escaping @MainActor (FeelTuning, Double) -> (any FeelPlaying)? = { _, _ in nil },
                makeSession: @escaping @MainActor (SessionRequest) async throws -> any RunSessionDriving,
                loadConfig: @escaping @MainActor () throws -> GameConfig = { try GameConfig.loadFromBundle() }) {
        self.flags = flags; self.makeSaveStore = makeSaveStore; self.ads = ads; self.leaderboards = leaderboards
        self.age = age; self.makeFeel = makeFeel; self.makeSession = makeSession; self.loadConfig = loadConfig
    }

    /// Slice wiring: the real world, the file save in Application Support with a Keychain key, live haptics and
    /// audio, no ads. `leaderboards` comes from the App target's compile-gated `App/Competitive/` code (D-A08); it
    /// is ignored and replaced by `DisabledLeaderboards` whenever competitive features are off, as a second guard.
    public static func slice(flags: FeatureFlags,
                             leaderboards: any LeaderboardService = DisabledLeaderboards(),
                             bundleID: String = Bundle.main.bundleIdentifier ?? "com.adarshanil.londondrive") -> AppServices {
        AppServices(
            flags: flags,
            makeSaveStore: { limits in
                #if DEBUG
                if DebugLaunch.flag("-uiFreshSave") { try? FileManager.default.removeItem(at: FileSaveStore.defaultDirectory()) }
                #endif
                return FileSaveStore(directory: try FileSaveStore.defaultDirectory(),
                                     keys: KeychainSaveKeyStore(service: bundleID), limits: limits)
            },
            ads: NoAdsProvider(),
            leaderboards: flags.competitiveFeaturesEnabled ? leaderboards : DisabledLeaderboards(),
            age: UnknownAgeAssurance(),
            makeFeel: { tuning, mphPerMps in FeelPlayer.live(tuning: tuning, mphPerMps: mphPerMps) },
            makeSession: { request in
                #if DEBUG
                if DebugLaunch.value("-uiScenario") != nil { return PreviewRunSession.fromLaunchArguments() }
                #endif
                let sources = try RunSession.bundledSources()
                let session = try await RunSession.load(setup: request.setup, tuningSource: sources.tuning,
                                                        routeSource: sources.routes, firstRun: request.firstRun,
                                                        reduceMotion: request.reduceMotion)
                #if DEBUG
                if DebugLaunch.flag("-autopilot") { session.autopilot = true }
                #endif
                return session
            })
    }

    /// The ranked toggle is shown only in the 13+ build (GDD 5.1).
    public var showsRankedToggle: Bool { flags.competitiveFeaturesEnabled }
}

#if DEBUG
/// Launch arguments for simulator checks and UI tests. Compiled out of Release builds.
enum DebugLaunch {
    static func value(_ key: String, _ args: [String] = ProcessInfo.processInfo.arguments) -> String? {
        args.firstIndex(of: key).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
    }
    static func flag(_ key: String) -> Bool { value(key).map { $0 == "YES" } ?? false }
}
#endif
