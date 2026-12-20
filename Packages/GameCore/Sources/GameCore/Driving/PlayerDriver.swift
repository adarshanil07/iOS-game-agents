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

    private(set) var dynamics = PlayerDynamics()
    private var spinSecondsLeft = 0.0
    private var wreck: PendingRespawn?
    private var wrongWaySeconds = 0.0
    private var stuckSeconds = 0.0
    private var barrierTouching = false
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
    }

    // MARK: Moving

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
        dynamics.advance(&car, input: input, controlled: spinSecondsLeft == 0, stats: stats, dt: dt)
        if let y = RoadEdges.surfaceHeight(at: car.pose.position, size: car.size, road: road) { car.pose.position.y = y }
        resolveBarrier(&car, before: before, road: road, tick: tick, fx: &fx)
    }

    private mutating func resolveBarrier(_ car: inout VehicleState, before: Pose, road: any RoadQuerying, tick: UInt64,
                                         fx: inout DriveEffects) {
        guard let point = RoadEdges.offRoadPoint(car, road: road) else {
            if let n = barrierNormal, dot(DMath.forward(yaw: car.pose.yaw) * car.speedMps, n) > 0 { return }
            barrierTouching = false
            barrierNormal = nil
            return
        }
        let taperN = RoadEdges.taperNormal(at: point, car: car, road: road)
        let n = taperN ?? RoadEdges.outwardNormal(at: point, car: car, road: road)
        if taperN == nil, crossesFinish(car, wallNormal: n, road: road) {
            barrierTouching = false
            barrierNormal = nil
            return
        }
        barrierNormal = n
        let f = DMath.forward(yaw: car.pose.yaw)
        let velocity = f * car.speedMps
        let into = max(0, dot(velocity, n))
        let preImpactSpeed = abs(car.speedMps)
        let slide = velocity - n * into
        // Slide along the barrier if that is clear, otherwise stay where the car was.
        var moved = car
        moved.pose.position = Vec3(before.position.x + slide.x * dt, car.pose.position.y, before.position.z + slide.y * dt)
        if RoadEdges.offRoadPoint(moved, road: road) == nil {
            car.pose.position = moved.pose.position
        } else if taperN != nil, retrySlide(&moved, n: n, road: road) {
            car.pose.position = moved.pose.position
        } else {
            car.pose = Pose(position: before.position, yaw: before.yaw)
        }
        car.speedMps = dot(slide, f)
        if !barrierTouching, into > 0 {
            applyContact(&car, other: .barrier, relativeSpeedMps: into, preImpactSpeed: preImpactSpeed,
                         at: point, tick: tick, fx: &fx)
        }
        barrierTouching = true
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

    /// Tests the car against other vehicles (traffic and police, sorted by id). New overlaps become contacts.
    mutating func resolveContacts(_ car: inout VehicleState, others: [VehicleState], tick: UInt64, fx: inout DriveEffects) {
        var nowTouching: [VehicleID] = []
        for other in others {
            guard let push = FootprintBox(car).pushOut(of: FootprintBox(other)) else { continue }
            nowTouching.append(other.id)
            let preSpeed = car.speedMps
            car.pose.position.x += push.x
            car.pose.position.z += push.y
            if touching.contains(other.id) || car.spinning || wreck != nil { continue }
            let mine = DMath.forward(yaw: car.pose.yaw) * preSpeed
            let theirs = DMath.forward(yaw: other.pose.yaw) * other.speedMps
            let rel = mine - theirs
            let relative = (rel.x * rel.x + rel.y * rel.y).squareRoot()
            applyContact(&car, other: .vehicle(other.id), relativeSpeedMps: relative, preImpactSpeed: abs(preSpeed),
                         at: car.pose.position, tick: tick, fx: &fx)
            if case .traffic = other.kind { fx.trafficContacts.append((other.id, relative)) }
        }
        touching = nowTouching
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
            car.speedMps *= contact.crashSpeedRetainedFraction
            car.spinning = true
            spinSecondsLeft = contact.crashSpinSeconds
            fx.crashes += 1
            addPenalty(.crash, seconds: penalties.crashTimePenaltySeconds, tick: tick, fx: &fx)
        case .wreck:
            car.speedMps = 0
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
        touching = []
        prompts = .none
        dynamics.stop()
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
