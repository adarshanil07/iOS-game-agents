// Owner: gameplay-engineer. Starter stub from T-003: countdown and GO only, no driving yet.
import CoreContracts
import TrafficAI
import PoliceAI
import Enforcement

/// The headless game. `Simulation(setup:tuning:road:)` + `step(input:dt:)` is the entry point for
/// GameWorld, the playtest harness and QA replay tests.
public struct Simulation: GameSimulation {
    public private(set) var state: RunState
    public let tickRate: TickRate
    private let tuning: CoreTuning
    private let road: any RoadQuerying
    private var traffic = TrafficDirector()
    private var police = PoliceDirector()
    private var enforcement = CameraEnforcer()
    private var ids = VehicleIDAllocator()
    private var trafficRNG: SeededGenerator
    private var policeRNG: SeededGenerator
    private var enforcementRNG: SeededGenerator

    public init(setup: RunSetup, tuning: CoreTuning, road: any RoadQuerying) {
        self.tuning = tuning
        self.road = road
        self.tickRate = tuning.tickRate
        trafficRNG = .stream(.traffic, seed: setup.seed)
        policeRNG = .stream(.police, seed: setup.seed)
        enforcementRNG = .stream(.enforcement, seed: setup.seed)
        let start = road.pose(on: LaneRef(road: "start", lane: 0), atDistance: 0) ?? Pose(position: .zero, yaw: 0)
        let player = VehicleState(id: .player, kind: .player(setup.car), pose: start, speedMps: 0, steerAngle: 0,
                                  lane: nil, indicator: .none, lights: [], spinning: false, size: Vec3(3.9, 1.5, 1.75))
        state = RunState(
            setup: setup, tick: 0, phase: .countdown(secondsLeft: tuning.modes.countdown.seconds), drivenSeconds: 0,
            player: player, vehicles: [],
            route: RouteProgress(distanceAlongMetres: 0, totalMetres: road.routeLengthMetres, speedLimitMph: 0,
                                 onSideRoad: false, wrongWay: false, nextCamera: nil),
            score: .zero, penalties: [], signals: [], pursuit: nil, prompts: .none)
    }

    public mutating func step(input: PlayerInput, dt: Double) -> [GameEvent] {
        precondition(dt == tickRate.dt, "Simulation must be stepped at its fixed tick")
        var events: [GameEvent] = []
        state.tick += 1
        switch state.phase {
        case .countdown(let left):
            let next = left - dt
            if next <= 0 {
                state.phase = .running
                events.append(.go)
            } else {
                if Int(left.rounded(.up)) != Int(next.rounded(.up)) { events.append(.countdown(secondsLeft: Int(next.rounded(.up)))) }
                state.phase = .countdown(secondsLeft: next)
            }
        case .running:
            state.drivenSeconds += dt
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
