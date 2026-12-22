// Owner: gameplay-engineer. T-023: driving and contact, wired to traffic, police and enforcement.
import CoreContracts
import RoadNetwork
import TrafficAI
import PoliceAI
import Enforcement

/// The headless game. `try Simulation(setup:tuning:road:)` + `step(input:dt:)` is the entry point for
/// GameWorld, the playtest harness and QA replay tests. The seed is `setup.seed`; `road` is any
/// `RoadQuerying` (`RoadNetwork.RoadGraph` in the game, a fake road in tests).
public struct Simulation: GameSimulation {
    public internal(set) var state: RunState
    public let tickRate: TickRate
    let tuning: CoreTuning
    let road: any RoadQuerying
    /// Countdown length in whole ticks (`modes.json: countdown.seconds` x tick rate), so GO lands on the
    /// same tick on every device; no floating-point time accumulates.
    let countdownTicks: UInt64
    /// The first-launch tutorial run: no Coin fines, thinner traffic, the van at its fixed spot.
    let firstRun: Bool
    var driver: PlayerDriver
    var traffic: TrafficDirector
    var police = PoliceDirector()
    var enforcement: CameraEnforcer
    var ids = VehicleIDAllocator()
    var trafficRNG: SeededGenerator
    var policeRNG: SeededGenerator
    var enforcementRNG: SeededGenerator
    var stats = RunStats()
    var scorer = ScoreKeeper()
    /// Time Trial gold, silver, bronze and cap summed over the run's sections; nil if a section has no entry.
    let medalThresholds: ModeRules.TimeTrialMedals?
    /// Unrounded time to drive the section at exactly each posted limit (Clean Licence medals); nil if unknown.
    let limitTimeSeconds: Double?
    /// Whether this run's mode earns the speed bonus (`scoring.json: speedBonus.modes`).
    let speedBonusMode: Bool
    /// A contact happened in the tick `stepRunning` just simulated (the same signal that resets the clean stretch).
    var contactThisTick = false

    /// Throws `DataError.invalid` if `setup.car` is not in `cars.json`, the countdown is negative or not finite,
    /// or the tuning or route data cannot support traffic and cameras.
    /// - Parameter firstRun: true for the first-launch tutorial run (`tutorial.json: firstRun`).
    public init(setup: RunSetup, tuning: CoreTuning, road: any RoadQuerying, firstRun: Bool = false) throws {
        self.tuning = tuning
        self.road = road
        self.firstRun = firstRun
        self.tickRate = tuning.tickRate
        let countdownSeconds = tuning.modes.countdown.seconds
        guard countdownSeconds.isFinite, countdownSeconds >= 0 else {
            throw DataError.invalid(file: ModesTuning.fileName, reason: "countdown.seconds must be >= 0")
        }
        countdownTicks = UInt64((countdownSeconds * Double(tuning.tickRate.hz)).rounded())
        trafficRNG = .stream(.traffic, seed: setup.seed)
        policeRNG = .stream(.police, seed: setup.seed)
        enforcementRNG = .stream(.enforcement, seed: setup.seed)
        speedBonusMode = tuning.scoringRules.speedBonus.modes.contains(setup.mode.rawValue)
        medalThresholds = Self.timeTrialThresholds(for: setup.sections, rules: tuning.modeRules)
        limitTimeSeconds = (road as? RoadGraph).flatMap {
            RouteLimitTime.seconds(roads: $0.sections.flatMap(\.roads), mphToMps: tuning.world.mphToMps)
        }
        let car = try tuning.cars.car(setup.car)
        driver = PlayerDriver(car: car, setup: setup, tuning: tuning)

        var trafficTuning = tuning.traffic
        if firstRun {
            for key in trafficTuning.densityVehiclesPerLaneKm.keys.sorted() {
                trafficTuning.densityVehiclesPerLaneKm[key]? *= tuning.tutorial.firstRun.trafficDensityFactor
            }
        }
        let tags = (road as? RoadGraph).map { graph in
            var opposing: [RoadID: [RoadID]] = [:]
            for id in graph.roadIDs {
                let partners = graph.opposingRoads(of: id)
                if !partners.isEmpty { opposing[id] = partners }
            }
            return TrafficRoadTags(roads: graph.sections.flatMap(\.roads), opposing: opposing)
        } ?? TrafficRoadTags()
        traffic = try TrafficDirector(tuning: trafficTuning, mphToMps: tuning.world.mphToMps, tags: tags)
        let van = VanRunInfo(mode: setup.mode, sections: setup.sections, vanSeed: setup.vanSeed, firstRun: firstRun,
                             firstRunCandidate: firstRun ? CameraID(tuning.tutorial.firstRun.mobileVanCandidateId) : nil)
        enforcement = try CameraEnforcer(tuning: tuning.enforcement, mphToMps: tuning.world.mphToMps, road: road, run: van)

        let player = VehicleState(id: .player, kind: .player(setup.car), pose: road.startPose, speedMps: 0,
                                  steerAngle: 0, lane: nil, indicator: .none, lights: [], spinning: false,
                                  size: car.size)
        state = RunState(
            setup: setup, tick: 0, phase: .countdown(secondsLeft: Double(countdownTicks) * tuning.tickRate.dt),
            drivenSeconds: 0, player: player, vehicles: [],
            route: RouteProgress(distanceAlongMetres: 0, totalMetres: road.routeLengthMetres, speedLimitMph: 0,
                                 onSideRoad: false, wrongWay: false, nextCamera: nil),
            score: .zero, penalties: [], signals: [], pursuit: nil, prompts: .none)
        state.route = routeProgress(player: player, position: road.routePosition(of: player.pose.position), nextCamera: nil)
        scorer.rebase(to: state.route.distanceAlongMetres)
        scorer.furthestMetres = state.route.distanceAlongMetres
        if countdownTicks == 0 { state.phase = .running }
    }

    public mutating func step(input: PlayerInput, dt: Double) -> [GameEvent] {
        precondition(dt == tickRate.dt, "Simulation must be stepped at its fixed tick")
        var events: [GameEvent] = []
        state.tick += 1
        switch state.phase {
        case .countdown:
            events += stepWorldOnly()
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
            let tickEvents = stepRunning(input: input)
            events += tickEvents
            events += stepScoring(events: tickEvents)
        case .ended:
            break
        }
        return events
    }

    public mutating func quit() -> [GameEvent] {
        guard case .ended = state.phase else {
            var events: [GameEvent] = []
            closeDrift(.lost, events: &events)
            state.phase = .ended(.quit)
            return events + [.ended(makeResult(.quit))]
        }
        return []
    }
}
