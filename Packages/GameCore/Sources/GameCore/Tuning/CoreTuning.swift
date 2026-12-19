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

/// `data/tuning/cars.json` (only the fields GameCore reads so far).
public struct CarsTuning: TuningFile {
    public static let fileName = "cars.json"
    public struct Car: Decodable, Sendable {
        public var id: CarID
        public var lengthM: Double
        public var widthM: Double
        public var heightM: Double
        /// Bounding box in the `VehicleState.size` order: length, width, height.
        public var size: Vec3 { Vec3(lengthM, widthM, heightM) }
    }
    public var cars: [Car]

    public func car(_ id: CarID) throws -> Car {
        guard let car = cars.first(where: { $0.id == id }) else {
            throw DataError.invalid(file: Self.fileName, reason: "no car with id \(id)")
        }
        return car
    }
}

/// Every tuning file GameCore reads, loaded once per run.
public struct CoreTuning: Sendable {
    public var world: WorldTuning
    public var modes: ModesTuning
    public var cars: CarsTuning

    public init(world: WorldTuning, modes: ModesTuning, cars: CarsTuning) {
        self.world = world; self.modes = modes; self.cars = cars
    }

    public static func load(_ loader: TuningLoader) throws -> CoreTuning {
        CoreTuning(world: try loader.load(WorldTuning.self), modes: try loader.load(ModesTuning.self),
                   cars: try loader.load(CarsTuning.self))
    }

    public var tickRate: TickRate { TickRate(hz: world.simulation.fixedTickHz) }
}
