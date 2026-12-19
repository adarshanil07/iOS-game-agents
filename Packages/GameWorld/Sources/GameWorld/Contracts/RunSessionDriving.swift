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
    /// Same setup, same seed, fresh simulation.
    func restart()
    /// Ends the run as quit (nothing paid).
    func quit()
    /// Observers are held weakly and called on the main actor after each frame's ticks.
    func addObserver(_ observer: any GameEventObserver)
}

/// Reacts to simulation events: haptics/audio (GameServices via GameUI), tutorial, effects.
/// Never changes game state.
@MainActor
public protocol GameEventObserver: AnyObject {
    func handle(_ events: [GameEvent], hud: HUDSnapshot)
}
