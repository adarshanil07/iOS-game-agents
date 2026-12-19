// Owner: gameplay-engineer. Starter from T-003: only the fields the stub Simulation reads.
// Add each file's fields here as tasks need them (names match the JSON keys).
import CoreContracts

/// `data/tuning/world.json`.
public struct WorldTuning: TuningFile {
    public static let fileName = "world.json"
    public struct SimulationBlock: Decodable, Sendable { public var fixedTickHz: Int }
    public struct GameClockBlock: Decodable, Sendable { public var weekday: String; public var time: String }
    public var mapScale: Double
    public var mphToMps: Double
    public var simulation: SimulationBlock
    public var gameClock: GameClockBlock
}

/// `data/tuning/modes.json`.
public struct ModesTuning: TuningFile {
    public static let fileName = "modes.json"
    public struct Countdown: Decodable, Sendable { public var seconds: Double }
    public var countdown: Countdown
}

/// Every tuning file GameCore reads, loaded once per run.
public struct CoreTuning: Sendable {
    public var world: WorldTuning
    public var modes: ModesTuning

    public init(world: WorldTuning, modes: ModesTuning) { self.world = world; self.modes = modes }

    public static func load(_ loader: TuningLoader) throws -> CoreTuning {
        CoreTuning(world: try loader.load(WorldTuning.self), modes: try loader.load(ModesTuning.self))
    }

    public var tickRate: TickRate { TickRate(hz: world.simulation.fixedTickHz) }
}
