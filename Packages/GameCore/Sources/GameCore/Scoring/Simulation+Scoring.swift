// Owner: gameplay-engineer (T-026). One running tick of scoring: distance, near misses, chain, speed bonus,
// clean stretch (GDD 4.4, 4.5), then the finish line and the time cap (GDD 4.8).
import CoreContracts

extension Simulation {
    /// Scores the tick that `stepRunning` just simulated. `events` are that tick's events (contacts, resets,
    /// tickets); returns the scoring events and may end the run.
    mutating func stepScoring(events tickEvents: [GameEvent]) -> [GameEvent] {
        guard case .running = state.phase else {
            // The run ended inside `stepRunning` (an offence): a drift still open is banked, after `ended` (see T-103 report).
            var closing: [GameEvent] = []
            closeDrift(.banked, events: &closing)
            return closing
        }
        let rules = tuning.scoringRules
        let dt = tickRate.dt
        var events: [GameEvent] = []
        var contacted = contactThisTick
        var reset = false
        var legalPasses = 0
        for event in tickEvents {
            switch event {
            case .contact: contacted = true
            case .playerReset: reset = true
            case .cameraPassedLegally: legalPasses += 1
            default: break
            }
        }

        let metres = state.route.distanceAlongMetres
        if scorer.furthestMetres == nil { scorer.furthestMetres = metres }
        if scorer.previousMetres == nil { scorer.previousMetres = metres }
        if reset {
            scorer.rebase(to: metres)
            // A reset or teleport that jumps forward pays no distance for the jump.
            if let furthest = scorer.furthestMetres, metres > furthest { scorer.furthestMetres = metres }
            breakChain(&events)
            state.score.cleanStretchMetres = 0
        }

        // Chain window.
        if state.score.chain > 0 {
            state.score.chainSecondsLeft -= dt
            if state.score.chainSecondsLeft <= 0 { breakChain(&events) }
        }

        stepDrift(lostThisTick: contacted || reset, events: &events)
        let surfaceFoul = stepSurfaces(events: &events)
        if surfaceFoul { state.score.cleanStretchMetres = 0 }

        scoreNearMisses(contactEvents: tickEvents, rules: rules, events: &events)

        // Distance along the route direction: nothing for reversing, side roads or ground already paid for.
        let forward = metres - (scorer.previousMetres ?? metres)
        scorer.previousMetres = metres
        let onRoute = !state.route.onSideRoad
        if onRoute, let furthest = scorer.furthestMetres, metres > furthest {
            let rate = state.setup.mode == .cleanLicence ? rules.cleanLicence.distancePointsPerMetre : rules.distancePointsPerMetre
            scorer.total += (metres - furthest) * rate
            scorer.furthestMetres = metres
        }

        // Clean stretch (a contact this tick already reset it to 0).
        if onRoute, !contacted, !reset, !surfaceFoul, forward > 0 {
            state.score.cleanStretchMetres += forward
            let length = rules.cleanStretch.lengthMetres
            while length > 0, state.score.cleanStretchMetres >= length {
                state.score.cleanStretchMetres -= length
                scorer.total += Double(rules.cleanStretch.points)
                events.append(.cleanStretch(points: rules.cleanStretch.points))
            }
        }

        // Speed bonus (Time Trial and Shake the Tail).
        let fast = speedBonusMode && state.player.speedMps > rules.speedBonus.thresholdMps
        if fast {
            scorer.total += rules.speedBonus.pointsPerSecond * dt
            if !scorer.speedBonusActive { events.append(.speedBonusStarted) }
        } else if scorer.speedBonusActive {
            events.append(.speedBonusEnded)
        }
        scorer.speedBonusActive = fast

        if state.setup.mode == .cleanLicence { scorer.total += Double(legalPasses * rules.cleanLicence.cameraPassedLegallyPoints) }

        updatePoints()
        if pendingOutcome != nil { closeDrift(.banked, events: &events) }     // before `ended`, as the contract says
        events += checkRunEnd()
        return events
    }

    mutating func updatePoints() { state.score.points = Economy.safeFloor(scorer.total) }

    /// Near miss: the longitudinal overlap with a vehicle ends with a closest gap in range and no contact (R-NM-1).
    private mutating func scoreNearMisses(contactEvents: [GameEvent], rules: ScoringRules, events: inout [GameEvent]) {
        let near = rules.nearMiss
        let player = FootprintBox(state.player)
        let pf = player.forward, pr = player.right
        var touched: [VehicleID] = []
        for event in contactEvents {
            if case .contact(let c) = event, case .vehicle(let id) = c.other { touched.append(id) }
        }
        for other in state.vehicles {
            if case .helicopter = other.kind { continue }
            let box = FootprintBox(other)
            let delta = box.centre - player.centre
            let lon = abs(dot(delta, pf))
            let lat = abs(dot(delta, pr))
            let halfLon = player.halfLength + abs(dot(box.forward, pf)) * box.halfLength + abs(dot(box.right, pf)) * box.halfWidth
            let halfLat = player.halfWidth + abs(dot(box.forward, pr)) * box.halfLength + abs(dot(box.right, pr)) * box.halfWidth
            let gap = lat - halfLat
            if lon < halfLon {
                var pass = scorer.passes[other.id] ?? ScoreKeeper.Pass(minGap: .infinity, speedAtMinGap: 0, contacted: false,
                                                                    lastSeenTick: state.tick)
                if gap < pass.minGap { pass.minGap = gap; pass.speedAtMinGap = state.player.speedMps }
                if gap <= 0 || touched.contains(other.id) { pass.contacted = true }
                pass.lastSeenTick = state.tick
                scorer.passes[other.id] = pass
            } else if let pass = scorer.passes.removeValue(forKey: other.id) {
                guard !pass.contacted, pass.minGap <= near.maxGapMetres, pass.speedAtMinGap >= near.minPlayerSpeedMps else { continue }
                registerNearMiss(of: other, pass: pass, rules: rules, events: &events)
            }
        }
        // A pass not seen this tick belongs to a vehicle that despawned mid-overlap: drop it, no points.
        if scorer.passes.values.contains(where: { $0.lastSeenTick != state.tick }) {
            scorer.passes = scorer.passes.filter { $0.value.lastSeenTick == state.tick }
        }
    }

    private mutating func registerNearMiss(of other: VehicleState, pass: ScoreKeeper.Pass, rules: ScoringRules,
                                           events: inout [GameEvent]) {
        let chain = state.score.chain > 0 ? state.score.chain + 1 : 1
        let multiplier = NearMissScoring.multiplier(chain: chain, rules: rules.chain)
        let points = NearMissScoring.points(gapMetres: pass.minGap, playerSpeedMps: pass.speedAtMinGap, kind: other.kind,
                                            chainMultiplier: multiplier, rules: rules)
        state.score.chain = chain
        state.score.chainMultiplier = multiplier
        state.score.chainSecondsLeft = rules.chain.windowSeconds
        state.score.nearMisses += 1
        stats.nearMisses += 1
        stats.longestChain = max(stats.longestChain, chain)
        scorer.total += Double(points)
        events.append(.nearMiss(.init(vehicle: other.id, gapMetres: pass.minGap, points: points, chain: chain, multiplier: multiplier)))
    }

    /// Finish line (front bumper reaches the route end) and the Time Trial cap.
    private mutating func checkRunEnd() -> [GameEvent] {
        guard let outcome = pendingOutcome else { return [] }
        if outcome == .finished || outcome == .madeIt {
            scorer.total += Double(tuning.scoringRules.sectionFinishPoints)
            updatePoints()
        }
        return end(outcome)
    }

    /// How the run ends this tick, if it does: the finish line or the Time Trial cap.
    private var pendingOutcome: RunOutcome? {
        let mode = state.setup.mode
        if mode != .freeRoam, !state.route.onSideRoad, state.route.distanceAlongMetres + state.player.size.x / 2 >= state.route.totalMetres {
            return mode == .shakeTheTail ? .madeIt : .finished
        }
        if mode == .timeTrial, let cap = medalThresholds?.timeCap, finalSeconds >= cap { return .outOfTime }
        return nil
    }

    mutating func end(_ outcome: RunOutcome) -> [GameEvent] {
        state.phase = .ended(outcome)
        return [.ended(makeResult(outcome))]
    }

    /// Driven time plus every time penalty (never below 0 each).
    var finalSeconds: Double {
        state.drivenSeconds + state.penalties.reduce(0) { $0 + max(0, $1.timeSeconds) }
    }
}
