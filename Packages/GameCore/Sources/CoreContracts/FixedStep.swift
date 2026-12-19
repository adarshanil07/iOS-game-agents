// Owner: technical-architect (contract). Do not edit; ask the architect.

/// Fixed simulation tick. The rate comes from `world.json: simulation.fixedTickHz` (60) and is fixed for
/// a run; ghosts, input logs and Drive Together all assume it.
public struct TickRate: Hashable, Codable, Sendable {
    public let hz: Int
    public init(hz: Int) { precondition(hz > 0, "tick rate must be positive"); self.hz = hz }
    /// Seconds per tick. Always pass exactly this as `dt` to `GameSimulation.step(input:dt:)`.
    public var dt: Double { 1.0 / Double(hz) }
    public static let standard = TickRate(hz: 60)
}

/// Turns variable frame time into whole fixed ticks (the classic accumulator).
///
/// Lives in GameCore so it is unit-tested; GameWorld owns one instance per run and calls `advance` once per
/// rendered frame. `alpha` is the interpolation factor between the previous and current simulation state
/// for smooth rendering at 120 Hz ProMotion.
public struct FixedStepAccumulator: Sendable {
    public let rate: TickRate
    /// Frames longer than this (in seconds) are clamped, so a hitch never triggers a long catch-up spiral.
    public let maxFrameSeconds: Double
    public private(set) var accumulated: Double = 0

    public init(rate: TickRate, maxFrameSeconds: Double = 0.25) {
        self.rate = rate
        self.maxFrameSeconds = maxFrameSeconds
    }

    /// Adds real frame time and returns how many fixed ticks to run now.
    public mutating func advance(frameSeconds: Double) -> Int {
        accumulated += min(max(frameSeconds, 0), maxFrameSeconds)
        let ticks = Int(accumulated / rate.dt)
        accumulated -= Double(ticks) * rate.dt
        return ticks
    }

    /// 0...1: how far between the last two ticks the current frame is.
    public var alpha: Double { min(max(accumulated / rate.dt, 0), 1) }

    public mutating func reset() { accumulated = 0 }
}
