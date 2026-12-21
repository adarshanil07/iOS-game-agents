// Owner: gameplay-engineer (T-023). GDD 4.1 R-DRV-1...6: driving, contact, respawn, wrong way and stuck.
import CoreContracts

/// Everything that decides how the player's car moves and what contact does to it. The Simulation calls
/// `drive`, then steps traffic, then `resolveContacts`, then `monitor`.
struct PlayerDriver: Sendable {
    let stats: CarStats
    let contact: CarsTuning.Contact
    let wrongWay: WorldTuning.WrongWay
    let stuck: WorldTuning.Stuck
    let penalties: ScoringTuning.Penalties
    let mode: GameMode
    let dt: Double
    let assistLevels: DrivingAssists
    let assistTuning: AssistTuning
    private var surfaces: SurfaceProbe

    private(set) var dynamics = PlayerDynamics()
    private var spinSecondsLeft = 0.0
    private var wreck: PendingRespawn?
    private var wrongWaySeconds = 0.0
    private var stuckSeconds = 0.0
    private var barrierTouching = false
    private var barrierClearSeconds = 0.0
    /// Outward normal of the barrier last touched; touching lasts while the car still heads into it.
    private var barrierNormal: Vec2?
    private var touching: [VehicleID] = []
    private(set) var prompts = Prompts.none
    private(set) var headingIsWrong = false

    private struct PendingRespawn: Sendable { var secondsLeft: Double; var speedMps: Double }

    init(car: CarsTuning.Car, setup: RunSetup, tuning: CoreTuning) {
        stats = CarStats(car: car, ranked: setup.ranked, tuning: tuning)
        contact = tuning.cars.contact
        wrongWay = tuning.world.wrongWay
        stuck = tuning.world.stuck
        penalties = tuning.scoring.penalties
        mode = setup.mode
        dt = tuning.tickRate.dt
        assistLevels = setup.effectiveAssists
        assistTuning = tuning.controls.assists ?? AssistTuning()
        surfaces = SurfaceProbe(tuning.world.surfaces ?? SurfaceTuning())
    }

    // MARK: Moving

    /// A test seam moved the car: drop any slide so it starts from clean motion.
    mutating func settleDynamics() { dynamics.settle() }

    /// Moves the car one tick: pedals, wheel, kerbs and blocks, wreck respawn.
    mutating func drive(_ car: inout VehicleState, input: PlayerInput, road: any RoadQuerying, tick: UInt64, fx: inout DriveEffects) {
        if input.buttons.contains(.reset) {
            reset(&car, reason: .playerRequested, road: road, tick: tick, fx: &fx)
            return
        }
        if var pending = wreck {
            pending.secondsLeft -= dt
            if pending.secondsLeft <= 0 {
                wreck = nil
                respawn(&car, speedMps: pending.speedMps, road: road)
                fx.events.append(.playerReset(.wreck))
            } else {
                wreck = pending
            }
            return
        }
        if spinSecondsLeft > 0 {
            spinSecondsLeft -= dt
            if spinSecondsLeft <= 0 { spinSecondsLeft = 0; car.spinning = false }
        }
        let before = car.pose
        let env = surfaces.sample(car, handling: stats.handling, road: road)
        dynamics.advance(&car, input: input, controlled: spinSecondsLeft == 0, stats: stats, env: env,
                         assists: AssistStrengths(assistLevels, tuning: assistTuning),
                         fullAssists: AssistStrengths(.init(steering: .high, stability: .high, traction: .high, abs: .high, counterSteer: .high),
                                                      tuning: assistTuning), dt: dt)
        if let y = RoadEdges.surfaceHeight(at: car.pose.position, size: car.size, road: road) { car.pose.position.y = y }
        resolveBarrier(&car, before: before, road: road, tick: tick, fx: &fx)
    }

    private mutating func resolveBarrier(_ car: inout VehicleState, before: Pose, road: any RoadQuerying, tick: UInt64,
                                         fx: inout DriveEffects) {
        guard let point = RoadEdges.offRoadPoint(car, road: road) else {
            if let n = barrierNormal, dot(Self.worldVelocity(car, dynamics: dynamics), n) > 0 { return }
            // A real car rebounds and rubs the wall again: it only counts as a new contact after `barrierClearSeconds` clear of it.
            barrierClearSeconds += dt
            if barrierClearSeconds >= stats.handling.barrierClearSeconds {
                barrierTouching = false
                barrierNormal = nil
            }
            return
        }
        barrierClearSeconds = 0
        let taperN = RoadEdges.taperNormal(at: point, car: car, road: road)
        let n = taperN ?? RoadEdges.outwardNormal(at: point, car: car, road: road)
        if taperN == nil, crossesFinish(car, wallNormal: n, road: road) {
            barrierTouching = false
            barrierNormal = nil
            return
        }
        barrierNormal = n
        let f = DMath.forward(yaw: car.pose.yaw)
        let velocity = Self.worldVelocity(car, dynamics: dynamics)
        let into = max(0, dot(velocity, n))
        let preImpactSpeed = abs(car.speedMps)
        let slide = velocity - n * into
        // Slide along the barrier if that is clear, otherwise stay where the car was.
        var moved = car
        moved.pose.position = Vec3(before.position.x + slide.x * dt, car.pose.position.y, before.position.z + slide.y * dt)
        if RoadEdges.offRoadPoint(moved, road: road) == nil || escapesOverlap(moved, from: car, before: before, road: road) {
            car.pose.position = moved.pose.position
        } else if taperN != nil, retrySlide(&moved, n: n, road: road) {
            car.pose.position = moved.pose.position
        } else {
            // Blocked: stay where the car was but let it turn (the wheel can free the nose), and scrub speed.
            car.pose.position = before.position
            car.speedMps *= stats.handling.barrierScrub
            dynamics.scrub(stats.handling.barrierScrub)
            // T-118: the wheel may free the nose, never turn the car INTO the wall. A car wedged in a gap (the verge between
            // a road edge and a side road's block) that rotated there would sit overlapping the wall, and every later
            // move, even backing out, is rejected because the new pose is off the road: pinned for good.
            if car.pose.yaw != before.yaw, RoadEdges.offRoadPoint(car, road: road) != nil {
                var turned = car
                turned.pose.yaw = before.yaw
                if RoadEdges.offRoadPoint(turned, road: road) == nil {
                    car.pose.yaw = before.yaw
                    dynamics.guideAlong(&car)
                }
            }
        }
        if into > 0 {
            var closing = into
            if taperN != nil || into <= contact.scrapeMaxRelativeSpeedMps {
                // A scrape (and any angled lane-drop kerb, D-A19) slides the car along the wall at the speed it keeps
                // along it, without the spin an impulse would add: a held lane survives a rub. Harder hits are impulses.
                if taperN == nil, barrierTouching, into <= stats.handling.barrierRubMaxSine * max(abs(car.speedMps), 1e-6) {
                    // Already rubbing at a shallow angle (a head-on hit still stops the car): the wall has taken its share on the first touch; a held wheel then only rubs (friction).
                    car.speedMps *= max(0, 1 - stats.handling.barrierRubDecayPerSecond * dt)
                } else {
                    car.speedMps = dot(slide, f)
                }
                dynamics.guideAlong(&car)
            } else {
                // The wall takes the car's momentum along its normal (restitution) and some along its face (friction),
                // and the offset of the contact point spins the car. Closing speed, not total speed, sizes the hit.
                closing = dynamics.applyImpulse(&car, at: Plan.xz(point), normal: n, otherVelocity: .zero, otherMass: nil,
                                                restitution: stats.handling.restitutionWall,
                                                friction: stats.handling.frictionWall, p: stats.handling)
            }
            if !barrierTouching {
                applyContact(&car, other: .barrier, relativeSpeedMps: closing, preImpactSpeed: preImpactSpeed,
                             at: point, tick: tick, fx: &fx)
            }
        }
        barrierTouching = true
    }

    /// T-118: a car that starts a tick already overlapping a wall (placed or spawned there, or squeezed by a tapering kerb) would
    /// otherwise never move again, since every pose it can reach is also off the road. Its slide along the wall (the part of its
    /// velocity that goes into the wall is already removed) is accepted so it can leave.
    /// A car that already overlapped a wall may still move, but only to a pose whose overlap is no deeper: a slide
    /// at a corner or gate end must not carry it across a second wall (T-118).
    private func escapesOverlap(_ moved: VehicleState, from car: VehicleState, before: Pose, road: any RoadQuerying) -> Bool {
        var previous = car
        previous.pose = before
        let was = RoadEdges.overlapDepth(previous, road: road)
        guard was > 0 else { return false }
        return RoadEdges.overlapDepth(moved, road: road) <= was
    }

    /// The finish is judged after the car has moved, and a fast car's nose can be past the road end (plus kerb
    /// slack) on that tick. The end of the route's last road is therefore no wall to a car driving forwards onto
    /// it: only the head-on end normal near the finish is waived, never a side kerb, a block or another end.
    private func crossesFinish(_ car: VehicleState, wallNormal n: Vec2, road: any RoadQuerying) -> Bool {
        guard mode != .freeRoam, car.speedMps >= 0, !car.spinning,
              let route = road.routePosition(of: car.pose.position), !route.onSideRoad else { return false }
        guard route.distanceAlongMetres + car.size.x / 2 >= road.routeLengthMetres - 2 else { return false }
        return dot(n, DMath.forward(yaw: route.routeYaw)) > 0.9
    }

    /// At a bend in the centre line the slide along a taper kerb can end just off the road: nudge it 0.05 m in
    /// along the kerb normal once. True when the nudged position is on the road.
    private func retrySlide(_ moved: inout VehicleState, n: Vec2, road: any RoadQuerying) -> Bool {
        moved.pose.position.x -= n.x * 0.05
        moved.pose.position.z -= n.y * 0.05
        return RoadEdges.offRoadPoint(moved, road: road) == nil
    }

    // MARK: Contact

    /// Tests the car against other vehicles (traffic and police, sorted by id). New overlaps become contacts; the
    /// car takes an impulse along the contact normal (the other vehicle is pushed by `TrafficModel.applyContact`).
    mutating func resolveContacts(_ car: inout VehicleState, others: [VehicleState], tick: UInt64, fx: inout DriveEffects) {
        var nowTouching: [VehicleID] = []
        let p = stats.handling
        for other in others {
            let box = FootprintBox(car)
            guard let push = box.pushOut(of: FootprintBox(other)) else { continue }
            nowTouching.append(other.id)
            let preSpeed = car.speedMps
            car.pose.position.x += push.x
            car.pose.position.z += push.y
            let length = (push.x * push.x + push.y * push.y).squareRoot()
            guard length > 1e-9 else { continue }
            // Normal from the car into the other vehicle; contact point = the car's corner deepest along it.
            let into = Vec2(-push.x / length, -push.y / length)
            if wreck != nil { continue }
            let corner = deepestCorner(of: box, along: into)
            let theirs = DMath.forward(yaw: other.pose.yaw) * other.speedMps
            let closing = dynamics.applyImpulse(&car, at: corner, normal: into, otherVelocity: theirs,
                                                otherMass: p.mass(of: other.kind, size: other.size),
                                                restitution: p.restitutionCar, friction: p.frictionCar, p: p)
            if touching.contains(other.id) || car.spinning || closing <= 0 { continue }
            applyContact(&car, other: .vehicle(other.id), relativeSpeedMps: closing, preImpactSpeed: abs(preSpeed),
                         at: car.pose.position, tick: tick, fx: &fx)
            if case .traffic = other.kind { fx.trafficContacts.append((other.id, closing)) }
        }
        touching = nowTouching
    }

    private func deepestCorner(of box: FootprintBox, along n: Vec2) -> Vec2 {
        var best = box.centre
        var bestDepth = -Double.infinity
        for lx in [-1.0, 1.0] {
            for ly in [-1.0, 1.0] {
                let c = box.centre + box.forward * (lx * box.halfLength) + box.right * (ly * box.halfWidth)
                let depth = dot(c - box.centre, n)
                if depth > bestDepth { bestDepth = depth; best = c }
            }
        }
        return best
    }

    /// Velocity of the car's centre in the world plane (forward speed plus sideways slide).
    static func worldVelocity(_ car: VehicleState, dynamics: PlayerDynamics) -> Vec2 {
        DMath.forward(yaw: car.pose.yaw) * car.speedMps - DMath.right(yaw: car.pose.yaw) * dynamics.vy
    }

    private mutating func applyContact(_ car: inout VehicleState, other: GameEvent.Contact.Other, relativeSpeedMps: Double,
                                       preImpactSpeed: Double, at position: Vec3, tick: UInt64, fx: inout DriveEffects) {
        guard !car.spinning, wreck == nil else { return }
        let severity: GameEvent.Contact.Severity
        if relativeSpeedMps <= contact.scrapeMaxRelativeSpeedMps { severity = .scrape }
        else if relativeSpeedMps < contact.wreckMinRelativeSpeedMps { severity = .crash }
        else { severity = .wreck }
        fx.events.append(.contact(.init(severity: severity, other: other, relativeSpeedMps: relativeSpeedMps, position: position)))
        fx.contactHappened = true
        switch severity {
        case .scrape:
            break
        case .crash:
            car.spinning = true
            spinSecondsLeft = stats.handling.controlLossSeconds
            dynamics.noteCrash(seconds: stats.handling.postCrashAssistSeconds + stats.handling.controlLossSeconds)
            fx.crashes += 1
            addPenalty(.crash, seconds: penalties.crashTimePenaltySeconds, tick: tick, fx: &fx)
        case .wreck:
            car.speedMps = 0
            dynamics.settle()
            car.spinning = true
            wreck = PendingRespawn(secondsLeft: contact.wreckRespawnDelaySeconds,
                                   speedMps: preImpactSpeed * contact.wreckRespawnSpeedFraction)
            fx.wrecks += 1
            addPenalty(.wreck, seconds: penalties.wreckTimePenaltySeconds, tick: tick, fx: &fx)
        }
    }

    private func addPenalty(_ reason: Penalty.Reason, seconds: Double, tick: UInt64, fx: inout DriveEffects) {
        guard mode == .timeTrial else { return }
        fx.penalties.append(Penalty(reason: reason, atTick: tick, timeSeconds: seconds, coinFine: 0))
    }

    // MARK: Wrong way, stuck, reset

    /// Wrong-way and stuck timers (R-DRV-5, R-DRV-6). Returns where the car is on the route.
    mutating func monitor(_ car: inout VehicleState, road: any RoadQuerying, tick: UInt64, fx: inout DriveEffects) -> RoutePosition? {
        let position = road.routePosition(of: car.pose.position)
        headingIsWrong = false
        if let position, !position.onSideRoad, wreck == nil {
            let travelYaw = car.speedMps < 0 ? car.pose.yaw + DMath.pi : car.pose.yaw
            let error = abs(DMath.wrap(travelYaw - position.routeYaw))
            headingIsWrong = error > wrongWay.headingErrorDegrees * DMath.pi / 180
        }
        wrongWaySeconds = headingIsWrong ? wrongWaySeconds + dt : 0
        let showWrongWay = wrongWaySeconds >= wrongWay.promptAfterSeconds
        if showWrongWay, !prompts.wrongWay { fx.events.append(.wrongWayPrompt) }
        prompts.wrongWay = showWrongWay

        stuckSeconds = abs(car.speedMps) < stuck.maxSpeedMps && wreck == nil ? stuckSeconds + dt : 0
        let offer = stuckSeconds >= stuck.secondsBeforeResetOffer
        if offer, !prompts.resetOffered { fx.events.append(.resetOffered) }
        prompts.resetOffered = offer

        if wrongWaySeconds >= wrongWay.autoResetAfterSeconds {
            reset(&car, reason: .wrongWay, road: road, tick: tick, fx: &fx)
            return road.routePosition(of: car.pose.position)
        }
        return position
    }

    /// R-DRV-5 placement: the nearest lane centre, facing the route direction, speed 0.
    mutating func reset(_ car: inout VehicleState, reason: GameEvent.ResetReason, road: any RoadQuerying, tick: UInt64,
                        fx: inout DriveEffects) {
        wreck = nil
        respawn(&car, speedMps: 0, road: road)
        fx.events.append(.playerReset(reason))
        addPenalty(.reset, seconds: penalties.resetTimePenaltySeconds, tick: tick, fx: &fx)
    }

    private mutating func respawn(_ car: inout VehicleState, speedMps: Double, road: any RoadQuerying) {
        car.pose = Self.placement(for: car, road: road)
        car.speedMps = speedMps
        car.steerAngle = 0
        car.spinning = false
        car.lights = []
        spinSecondsLeft = 0
        wrongWaySeconds = 0
        stuckSeconds = 0
        barrierTouching = false
        barrierNormal = nil
        barrierClearSeconds = 0
        touching = []
        prompts = .none
        dynamics.stop()
        surfaces.reset()
    }

    /// Nearest lane centre of the carriageway the car is on, facing the route direction. On a side road, the
    /// road's own heading or its reverse, whichever is closer to the route direction.
    static func placement(for car: VehicleState, road: any RoadQuerying) -> Pose {
        let reach = car.size.x + car.size.y
        guard let loc = road.locate(car.pose.position, maxDistance: reach),
              let lane = road.pose(on: loc.lane, atDistance: loc.distance) else { return car.pose }
        guard let route = road.routePosition(of: car.pose.position) else { return lane }
        var yaw = route.routeYaw
        if route.onSideRoad {
            let reversed = lane.yaw + DMath.pi
            yaw = abs(DMath.wrap(lane.yaw - yaw)) <= abs(DMath.wrap(reversed - yaw)) ? lane.yaw : DMath.wrap(reversed)
        }
        return Pose(position: lane.position, yaw: yaw)
    }
}
