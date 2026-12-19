// Owner: gameplay-engineer (T-023). One running tick: drive, traffic, contact, rules, cameras.
import CoreContracts
import TrafficAI
import PoliceAI
import Enforcement

extension Simulation {
    /// Traffic and police only (the countdown: the car waits on the line).
    mutating func stepWorldOnly() -> [GameEvent] {
        let world = makeWorld(previous: state.player)
        var events = traffic.step(world, police: police.units, ids: &ids, rng: &trafficRNG)
        events += police.step(world, traffic: traffic.vehicles, ids: &ids, rng: &policeRNG)
        state.vehicles = (traffic.vehicles + police.units).sorted { $0.id < $1.id }
        return events
    }

    mutating func stepRunning(input: PlayerInput) -> [GameEvent] {
        var previous = state.player
        var fx = DriveEffects()
        driver.drive(&state.player, input: input, road: road, tick: state.tick, fx: &fx)

        let world = makeWorld(previous: previous)
        var events = fx.events
        fx.events.removeAll(keepingCapacity: true)
        events += traffic.step(world, police: police.units, ids: &ids, rng: &trafficRNG)
        events += police.step(world, traffic: traffic.vehicles, ids: &ids, rng: &policeRNG)
        let others = (traffic.vehicles + police.units).sorted { $0.id < $1.id }
        driver.resolveContacts(&state.player, others: others, tick: state.tick, fx: &fx)
        for hit in fx.trafficContacts { traffic.applyContact(vehicle: hit.vehicle, relativeSpeedMps: hit.relativeSpeedMps) }
        let routePosition = driver.monitor(&state.player, road: road, tick: state.tick, fx: &fx)
        if fx.events.contains(where: { if case .playerReset = $0 { true } else { false } }) { previous = state.player }
        events += fx.events
        state.penalties += fx.penalties
        stats.crashes += fx.crashes
        stats.wrecks += fx.wrecks
        if fx.contactHappened {
            breakChain(&events)
            state.score.cleanStretchMetres = 0
        }

        // Cameras see the player after every move this tick.
        var enforcementWorld = makeWorld(previous: previous)
        enforcementWorld.player = state.player
        enforcement.updateTraffic(traffic.vehicles)
        let cameraEvents = enforcement.step(enforcementWorld, police: police.units, rng: &enforcementRNG)
        var nextCamera: CameraWarning?
        var runEnds = false
        for event in cameraEvents {
            switch event {
            case .ticket(var penalty):
                if firstRun, !tuning.tutorial.firstRun.ticketsFineCoins { penalty.coinFine = 0 }
                state.penalties.append(penalty)
                stats.tickets += 1
                events.append(.ticket(penalty))
                if let effect = tuning.enforcement.ticketEffectByMode[state.setup.mode.rawValue] {
                    if effect.breaksChain { breakChain(&events) }
                    if effect.endsRun { runEnds = true }
                }
            case .cameraWarning(let warning):
                if nextCamera.map({ warning.distanceMetres < $0.distanceMetres }) ?? true { nextCamera = warning }
                events.append(event)
            case .cameraPassedLegally:
                stats.camerasPassedLegally += 1
                events.append(event)
            default:
                events.append(event)
            }
        }

        let player = state.player
        state.vehicles = others
        state.prompts = driver.prompts
        state.route = routeProgress(player: player, position: routePosition, nextCamera: nextCamera)
        state.route.wrongWay = driver.headingIsWrong
        stats.metresDriven += abs(player.speedMps) * tickRate.dt
        stats.topSpeedMps = max(stats.topSpeedMps, player.speedMps)
        if runEnds {
            state.phase = .ended(.offence)
            events.append(.ended(makeResult(.offence, coins: 0)))
        }
        return events
    }

    func makeWorld(previous: VehicleState) -> WorldTick {
        let player = state.player
        let halfAngle = tuning.view.chase.verticalFovDegreesAtTopSpeed * DMath.pi / 180
        let view = ViewCone(apex: player.pose.position, yaw: player.pose.yaw, halfAngleRadians: halfAngle,
                            rangeMetres: tuning.traffic.spawnAheadMinMetres)
        return WorldTick(tick: state.tick, dt: tickRate.dt, mode: state.setup.mode, clock: state.setup.gameClock, road: road,
                         player: player, previousPlayer: previous, view: view, signals: state.signals)
    }

    func routeProgress(player: VehicleState, position: RoutePosition?, nextCamera: CameraWarning?) -> RouteProgress {
        var limit = state.route.speedLimitMph
        if let loc = road.locate(player.pose.position, maxDistance: player.size.x + player.size.y) {
            limit = road.speedLimitMph(on: loc.lane.road, atDistance: loc.distance)
        }
        return RouteProgress(distanceAlongMetres: position?.distanceAlongMetres ?? state.route.distanceAlongMetres,
                             totalMetres: road.routeLengthMetres, speedLimitMph: limit,
                             onSideRoad: position?.onSideRoad ?? false, wrongWay: false, nextCamera: nextCamera)
    }

    /// Ends the near-miss chain (a contact or a ticket that `breaksChain`).
    mutating func breakChain(_ events: inout [GameEvent]) {
        if state.score.chain > 0 { events.append(.chainBroken(length: state.score.chain)) }
        state.score.chain = 0
        state.score.chainMultiplier = 1
        state.score.chainSecondsLeft = 0
    }

    func makeResult(_ outcome: RunOutcome, coins: Int) -> RunResult {
        let penaltySeconds = state.penalties.reduce(0) { $0 + $1.timeSeconds }
        return RunResult(setup: state.setup, outcome: outcome, drivenSeconds: state.drivenSeconds,
                         finalSeconds: state.drivenSeconds + penaltySeconds, penalties: state.penalties,
                         points: outcome == .quit ? 0 : state.score.points, coinsEarned: coins, xpEarned: 0, medal: nil,
                         stats: stats)
    }

    /// Test seam: puts the player on a pose at a speed (a respawn-like teleport, no penalty).
    mutating func placePlayer(_ pose: Pose, speedMps: Double = 0) {
        state.player.pose = pose
        state.player.speedMps = speedMps
    }
}
