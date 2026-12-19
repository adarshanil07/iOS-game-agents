// Owner: technical-architect (contract). Do not edit; ask the architect.

/// The headless game: the only place game rules run.
///
/// Implemented by `GameCore.Simulation` (`try Simulation(setup:tuning:road:)`; the seed is `setup.seed`, the road
/// is a `RoadQuerying` such as `RoadNetwork.RoadGraph`). Driven by GameWorld at the fixed tick, by the
/// playtester's command-line harness and by QA replay tests, with no UI.
///
/// Determinism contract (GDD 4.11): the same `RunSetup` (incl. seed), tuning, route data and sequence of
/// inputs at the fixed tick produce an identical `state` after every step, on every device.
/// Rules that make this hold:
/// - every random draw uses a `SeededGenerator` stream derived from `setup.seed`;
/// - no `Date()`, no wall clock, no `Dictionary`/`Set` iteration order in logic (sort, or use arrays);
/// - no RealityKit/physics engine results feed back into rules;
/// - `dt` is always `TickRate.dt` of the run.
public protocol GameSimulation: Sendable {
    /// State after the most recent step (or the initial state).
    var state: RunState { get }
    /// The tick rate this simulation was created with.
    var tickRate: TickRate { get }
    /// Advances exactly one fixed tick. `dt` must equal `tickRate.dt`; implementations precondition this.
    /// Returns the events of this tick in order.
    mutating func step(input: PlayerInput, dt: Double) -> [GameEvent]
    /// Ends the run as quit (pause menu). Returns the `.ended` event.
    mutating func quit() -> [GameEvent]
}
