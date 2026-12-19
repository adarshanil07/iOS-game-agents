// Owner: gameplay-engineer. Starter stub from T-003: countdown and GO only, no driving yet.
import CoreContracts
import TrafficAI
import PoliceAI
import Enforcement

/// The headless game. `try Simulation(setup:tuning:road:)` + `step(input:dt:)` is the entry point for
/// GameWorld, the playtest harness and QA replay tests. The seed is `setup.seed`; `road` is any
/// `RoadQuerying` (`RoadNetwork.RoadGraph` in the game, a fake road in tests).
public struct Simulation: GameSimulation {
    public private(set) var state: RunState
    public let tickRate: TickRate
    private let tuning: CoreTuning
    private let road: any RoadQuerying
    /// Countdown length in whole ticks (`modes.json: countdown.seconds` x tick rate), so GO lands on the
    /// same tick on every device; no floating-point time accumulates.
    private let countdownTicks: UInt64
    private var traffic = TrafficDirector()
    private var police = PoliceDirector()
    private var enforcement = CameraEnforcer()
    private var ids = VehicleIDAllocator()
    private var trafficRNG: SeededGenerator
    private var policeRNG: SeededGenerator
    private var enforcementRNG: SeededGenerator

    /// Throws `DataError.invalid` if `setup.car` is not in `cars.json` or the countdown is negative or not finite.
    public init(setup: RunSetup, tuning: CoreTuning, road: any RoadQuerying) throws {
        self.tuning = tuning
        self.road = road
        self.tickRate = tuning.tickRate
        let countdownSeconds = tuning.modes.countdown.seconds
        guard countdownSeconds.isFinite, countdownSeconds >= 0 else {
            throw DataError.invalid(file: ModesTuning.fileName, reason: "countdown.seconds must be >= 0")
        }
        countdownTicks = UInt64((countdownSeconds * Double(tuning.tickRate.hz)).rounded())
        trafficRNG = .stream(.traffic, seed: setup.seed)
        policeRNG = .stream(.police, seed: setup.seed)
        enforcementRNG = .stream(.enforcement, seed: setup.seed)
        let car = try tuning.cars.car(setup.car)
        let player = VehicleState(id: .player, kind: .player(setup.car), pose: road.startPose, speedMps: 0,
                                  steerAngle: 0, lane: nil, indicator: .none, lights: [], spinning: false,
                                  size: car.size)
        state = RunState(
            setup: setup, tick: 0, phase: .countdown(secondsLeft: Double(countdownTicks) * tuning.tickRate.dt),
            drivenSeconds: 0, player: player, vehicles: [],
            route: RouteProgress(distanceAlongMetres: 0, totalMetres: road.routeLengthMetres, speedLimitMph: 0,
                                 onSideRoad: false, wrongWay: false, nextCamera: nil),
            score: .zero, penalties: [], signals: [], pursuit: nil, prompts: .none)
        if countdownTicks == 0 { state.phase = .running }
    }

    public mutating func step(input: PlayerInput, dt: Double) -> [GameEvent] {
        precondition(dt == tickRate.dt, "Simulation must be stepped at its fixed tick")
        var events: [GameEvent] = []
        state.tick += 1
        switch state.phase {
        case .countdown:
            if state.tick >= countdownTicks {
                state.phase = .running
                events.append(.go)
            } else {
                let left = countdownTicks - state.tick
                let hz = UInt64(tickRate.hz)
                // Whole seconds shown on the HUD: announce when the ceiling changes (3, 2, 1).
                let shownBefore = (left + 1 + hz - 1) / hz
                let shownNow = (left + hz - 1) / hz
                if shownNow != shownBefore { events.append(.countdown(secondsLeft: Int(shownNow))) }
                state.phase = .countdown(secondsLeft: Double(left) * dt)
            }
        case .running:
            state.drivenSeconds = Double(state.tick - countdownTicks) * dt
        case .ended:
            break
        }
        return events
    }

    public mutating func quit() -> [GameEvent] {
        guard case .ended = state.phase else {
            state.phase = .ended(.quit)
            let result = RunResult(setup: state.setup, outcome: .quit, drivenSeconds: state.drivenSeconds,
                                   finalSeconds: state.drivenSeconds, penalties: state.penalties, points: 0,
                                   coinsEarned: 0, xpEarned: 0, medal: nil, stats: RunStats())
            return [.ended(result)]
        }
        return []
    }
}
