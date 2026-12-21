// Owner: technical-architect (contract). Do not edit; ask the architect.
import CoreContracts
import Observation

/// The live run as GameUI sees it. Implemented by `GameWorld.RunSession` (gameplay-engineer), which owns the
/// `Simulation`, the `FixedStepAccumulator`, the input log and the RealityKit scene sync.
///
/// Per rendered frame (RealityKit `SceneEvents.Update`, main actor):
/// 1. read `input` (GameUI writes it from touches),
/// 2. run 0...n fixed ticks of the Simulation,
/// 3. forward the ticks' events to observers (feel, tutorial, HUD prompts),
/// 4. update entity transforms (interpolated with the accumulator's alpha) and publish `hud`.
@MainActor
public protocol RunSessionDriving: AnyObject, Observable {
    /// Latest HUD values; changes at most once per frame.
    var hud: HUDSnapshot { get }
    /// Set by GameUI's touch controls every frame; sampled once per tick.
    var input: PlayerInput { get set }
    /// Pausing stops ticks and freezes the scene; resuming resets the accumulator (no catch-up burst).
    var isPaused: Bool { get set }
    /// Non-nil once the run has ended.
    var result: RunResult? { get }
    /// Same setup (so the same `seed`, `vanSeed` and first-run flag), fresh simulation. If that fails,
    /// `restartError` is set and the old run stays on screen, paused.
    /// A new Time Trial attempt needs a fresh `vanSeed` (D-P10), so build a new session for it instead.
    func restart()
    /// Why the last `restart()` failed; nil when it worked. GameUI must show it and not resume the old run.
    var restartError: (any Error)? { get }
    /// Ends the run as quit (nothing paid).
    func quit()
    /// Observers are held weakly and called on the main actor after a frame's ticks, only when there were
    /// events. Per-frame work (engine sound) belongs in GameUI's frame loop, not in an observer.
    func addObserver(_ observer: any GameEventObserver)
    /// Applies a render quality from the next frame (T-122 C11). Safe mid-run: rendering only, the simulation
    /// and its replay are unaffected. GameUI calls it at session start and whenever the setting, the thermal
    /// tier or Reduce Motion changes.
    func setQuality(_ quality: RenderQuality)
}

extension RunSessionDriving {
    /// For sessions whose `restart()` cannot fail (scripted previews and fakes).
    public var restartError: (any Error)? { nil }
    /// For sessions that draw nothing (scripted previews and fakes): ignores the quality.
    public func setQuality(_ quality: RenderQuality) {}
}

/// Reacts to simulation events: haptics/audio (GameServices via GameUI), tutorial, effects.
/// Never changes game state.
@MainActor
public protocol GameEventObserver: AnyObject {
    func handle(_ events: [GameEvent], hud: HUDSnapshot)
}
