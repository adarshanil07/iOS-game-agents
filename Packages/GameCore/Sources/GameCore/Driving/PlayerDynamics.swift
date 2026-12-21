// Owner: gameplay-engineer (T-023, rewritten T-095). GDD 12.1: the arcade-realistic single-track vehicle model.
import CoreContracts

/// What the wheels are on this tick (see `SurfaceProbe`), as grip multipliers and drag.
struct WheelEnvironment: Sendable {
    var gripFront = 1.0
    var gripRear = 1.0
    var dragMps2 = 0.0
    var surfaceFront = RoadSurfaceKind.asphalt
    var surfaceRear = RoadSurfaceKind.asphalt
    var wheels: VehicleDynamicsState.WheelSurfaces?
    var kerbStrike = false
    var kerbKickMps = 0.0
}

/// Assist strengths for one tick, each 0...1 (`AssistTuning` applied to the run's levels).
struct AssistStrengths: Sendable {
    var steering = 0.0, stability = 0.0, traction = 0.0, abs = 0.0, counterSteer = 0.0

    init(_ levels: DrivingAssists, tuning: AssistTuning) {
        steering = AssistTuning.strength(levels.steering, in: tuning.steering)
        stability = AssistTuning.strength(levels.stability, in: tuning.stability)
        traction = AssistTuning.strength(levels.traction, in: tuning.traction)
        abs = AssistTuning.strength(levels.abs, in: tuning.abs)
        counterSteer = AssistTuning.strength(levels.counterSteer, in: tuning.counterSteer)
    }

    /// Everything at "high" (after a crash, `postCrashFullAssistSeconds`).
    mutating func raiseToFull(_ high: AssistStrengths) {
        steering = max(steering, high.steering); stability = max(stability, high.stability)
        traction = max(traction, high.traction); abs = max(abs, high.abs)
        counterSteer = max(counterSteer, high.counterSteer)
    }
}

/// The player's car: single-track (bicycle) model with tyre slip curves, weight transfer, a friction ellipse per
/// axle, ABS, traction control, stability and counter-steer assists, handbrake, gears and surfaces. Four substeps
/// per 60 Hz tick, Double arithmetic and `DMath` only, so a replay is bit-identical on every device.
///
/// Frames: the maths runs in the usual car frame (x forward, y LEFT, yaw rate positive to the left); the contract
/// fields flip the lateral sign (`VehicleDynamicsState.lateralMps` is positive to the right). `VehicleState.speedMps`
/// is the forward speed and is the authority between ticks (contact and test code may change it).
struct PlayerDynamics: Sendable {
    /// Seconds the brake has been held at a standstill.
    private(set) var reverseHoldSeconds = 0.0
    private(set) var reversing = false

    private(set) var vy = 0.0                // lateral velocity of the CG, left positive
    private(set) var yawRate = 0.0           // rad/s, left positive
    private var wheelCommand = 0.0           // driver's wheel angle before assists, right positive
    private var wheelApplied = 0.0           // wheel angle that reaches the tyres, right positive
    private var alphaFront = 0.0             // axle slip angles, left-defined (velocity left of the axle = positive)
    private var alphaRear = 0.0
    private var accelLong = 0.0              // filtered body accelerations, m/s^2
    private var accelLat = 0.0
    private var brakeRamp = 0.0
    private var handbrakeFactor = 1.0
    private var spinRatio = 0.0
    private var drifting = false
    private var gearbox: Gearbox?
    private var assistBoostLeft = 0.0
    private var verticalMps = 0.0
    private var kerbStrikeThisTick = false
    private var active: VehicleDynamicsState.ActiveAssists = []
    private(set) var state = VehicleDynamicsState.atRest

    // MARK: Tick

    /// Advances the car by one tick. With `controlled` false (spinning after a crash) the pedals and wheel are ignored.
    mutating func advance(_ car: inout VehicleState, input: PlayerInput, controlled: Bool, stats: CarStats,
                          env: WheelEnvironment, assists: AssistStrengths, fullAssists: AssistStrengths? = nil, dt: Double) {
        let p = stats.handling
        if gearbox == nil { gearbox = Gearbox(params: p) }
        let throttle = controlled ? input.throttle : 0
        let brake = controlled ? input.brake : 0
        let steerIn = controlled ? input.steer : 0
        let handbrake = controlled && input.held.contains(.handbrake)
        var strengths = assists
        if assistBoostLeft > 0 {
            assistBoostLeft = max(0, assistBoostLeft - dt)
            strengths.raiseToFull(fullAssists ?? AssistStrengths(.init(steering: .high, stability: .high, traction: .high, abs: .high,
                                                                       counterSteer: .high), tuning: AssistTuning()))
        }
        active = []
        kerbStrikeThisTick = env.kerbStrike
        if env.kerbStrike { verticalMps = env.kerbKickMps } else { verticalMps *= 0.85 }

        var vx = car.speedMps
        if reversing {
            vx = reverseSpeed(vx, throttle: throttle, brake: brake, p: p, dt: dt)
        } else {
            if vx < 0 { vx = 0 }
            vx = advanceForward(&car, vx: vx, throttle: throttle, brake: brake, steerIn: steerIn, handbrake: handbrake,
                         p: p, env: env, assists: strengths, dt: dt)
            if vx == 0, brake > 0, throttle == 0 {
                reverseHoldSeconds += dt
                if reverseHoldSeconds >= stats.holdBrakeToReverseSeconds { reversing = true }
            } else {
                reverseHoldSeconds = 0
            }
        }
        if reversing { moveReversing(&car, vx: vx, steerIn: steerIn, p: p, dt: dt) }
        car.speedMps = vx

        car.lights.remove([.brake, .reverse])
        if brake > 0 { car.lights.insert(.brake) }
        if reversing, vx < 0 { car.lights.insert(.reverse) }
        publish(&car, vx: vx, throttle: throttle, handbrake: handbrake, p: p, env: env)
    }

    // MARK: Forward driving

    private mutating func advanceForward(_ car: inout VehicleState, vx vxIn: Double, throttle: Double, brake: Double,
                                  steerIn: Double, handbrake: Bool, p: HandlingParams, env: WheelEnvironment,
                                  assists: AssistStrengths, dt: Double) -> Double {
        var vx = vxIn
        let g = DMath.standardGravity
        let h = dt / Double(p.substeps)
        let driveCut = gearbox?.update(speed: vx, throttle: throttle, dt: dt) ?? 1

        // Steering: shaped input, wheel angle chases it, then assists adjust what reaches the tyres.
        let wheel = steerWheel(steerIn: steerIn, vx: vx, handbrake: handbrake, p: p, assists: assists, dt: dt)
        wheelApplied = wheel

        // Brake pedal ramps up (the nose settles), drops at once.
        brakeRamp = brake > brakeRamp ? min(brake, brakeRamp + brake * dt / max(p.brakeRampSeconds, dt)) : brake
        let target = handbrake && vx >= p.handbrakeMinSpeed ? p.handbrakeRearGrip : 1.0
        if target < handbrakeFactor {
            handbrakeFactor = target
        } else {
            handbrakeFactor = min(target, handbrakeFactor + (1 - p.handbrakeRearGrip) * dt / max(p.handbrakeRecoverSeconds, dt))
        }
        let steerAmount = abs(steerIn) > 0.05 || abs(wheel) > 0.02
        var wheelSpinOut = 0.0
        var lockedOut = 0.0

        for _ in 0..<p.substeps {
            let speed = vx
            let shareF = min(max(p.staticFrontShare - (accelLong * p.cgHeight / p.wheelbase) / g, p.frontShareClamp.lowerBound),
                             p.frontShareClamp.upperBound)
            let aero = 1 + p.downforceGain * speed * speed
            let fzF = p.massKg * g * shareF
            let fzR = p.massKg * g * (1 - shareF)
            let staticF = p.massKg * g * p.staticFrontShare
            let staticR = p.massKg * g * (1 - p.staticFrontShare)
            func sensitivity(_ fz: Double, _ fzStatic: Double) -> Double {
                max(0.4, 1 - p.loadSensitivity * (fz / fzStatic - 1))
            }
            let peakF = p.gripG * p.frontGripBias * env.gripFront * aero * sensitivity(fzF, staticF) * fzF
            let peakR = p.gripG * env.gripRear * aero * handbrakeFactor * sensitivity(fzR, staticR) * fzR

            // Braking: ideal front/rear split by load, per-axle ABS (or lock-up), handbrake on the rear.
            let demandBrake = p.massKg * p.brakeMps2 * brakeRamp
            var brakeF = 0.0, brakeR = 0.0
            if speed > 0 {
                (brakeF, lockedOut) = limitBrake(demandBrake * shareF, peak: peakF, steering: steerAmount, p: p, assists: assists)
                var lockedR = 0.0
                (brakeR, lockedR) = limitBrake(demandBrake * (1 - shareF), peak: peakR, steering: steerAmount, p: p, assists: assists)
                lockedOut = max(lockedOut, lockedR)
                if handbrake {
                    let cap = speed >= p.handbrakeMinSpeed ? p.handbrakeCapFraction * peakR : peakR
                    brakeR += min(p.massKg * p.handbrakeRearBrake, max(0, cap - brakeR))
                }
            }

            // Driving: a(v) curve times throttle, then limited by the driven axle's grip; traction control trims it.
            let x = speed / p.topSpeedMps
            var drive = p.massKg * p.driveA0 * max(0, 1 - x * x) * throttle * driveCut
            var splitF = 0.0, splitR = 0.0
            switch p.layout {
            case .fwd: splitF = 1
            case .rwd: splitR = 1
            case .awd: splitF = 0.5; splitR = 0.5
            }
            let drivenPeak = splitF * peakF + splitR * peakR
            let limit = max(drivenPeak, 1)
            var over = drive / limit
            if over > 1, assists.traction > 0.01 {
                let allowed = 1 + (1 - assists.traction) * p.tractionAllowance
                if over > allowed { drive = limit * allowed; over = allowed }
                active.insert(.traction)
            }
            if over > 1 {
                wheelSpinOut = min(over - 1, 1.5)
                drive = limit * (1 - p.wheelspinDriveLoss * min(1, over - 1))
            } else {
                wheelSpinOut = 0
            }
            let driveF = drive * splitF, driveR = drive * splitR
            let fxF = driveF - brakeF
            let fxR = driveR - brakeR

            // Friction ellipse: longitudinal use shrinks the lateral force of the axle.
            func lateralScale(_ fx: Double, _ peak: Double) -> Double {
                guard peak > 1 else { return 0.1 }
                let u = min(abs(fx) / peak, 1)
                return max(0.1, (1 - u * u).squareRoot())
            }
            let scaleF = lateralScale(fxF, peakF)
            let scaleR = lateralScale(fxR, peakR)

            let vxe = max(vx, 0.2)
            alphaFront = DMath.atan2(vy + p.distFront * yawRate, vxe) - (-wheel)
            alphaRear = DMath.atan2(vy - p.distRear * yawRate, vxe)
            let fyF = -sign(alphaFront) * peakF * slipCurve(abs(alphaFront), peak: p.peakSlipFront, p: p) * scaleF
            let fyR = -sign(alphaRear) * peakR * slipCurve(abs(alphaRear), peak: p.peakSlipRear, p: p) * scaleR

            // Stability assist: a yaw moment that turns the car back towards its direction of travel once the rear
            // has slipped past half the limit. Off while the handbrake is held (that slide is wanted).
            var moment = 0.0
            if assists.stability > 0.01, !handbrake, speed > 3 {
                let limitSlip = 1.5707963267948966 + (p.minRearSlipLimit - 1.5707963267948966) * min(1, assists.stability / 0.9)
                let excess = max(0, abs(alphaRear) - p.stabilityOnsetFraction * limitSlip) / (p.stabilityOnsetFraction * limitSlip)
                if excess > 0 {
                    moment = sign(alphaRear) * p.yawInertia * p.stabilityGain * assists.stability * p.stabilityMomentGain * min(excess, 2)
                    active.insert(.stability)
                }
            }

            let deltaL = -wheel
            let cosD = DMath.cos(deltaL), sinD = DMath.sin(deltaL)
            let coasting = throttle == 0 && brakeRamp == 0 && !handbrake
            let bodyDrag = (coasting ? p.massKg * (p.coastBase + p.coastQuad * speed * speed) : 0)
                + (speed > 0.5 ? p.massKg * env.dragMps2 : 0)
            let fx = fxF * cosD - fyF * sinD + fxR - bodyDrag
            let fy = fxF * sinD + fyF * cosD + fyR
            let vxDot = fx / p.massKg + vy * yawRate
            let vyDot = fy / p.massKg - vx * yawRate
            let rDot = (p.distFront * (fxF * sinD + fyF * cosD) - p.distRear * fyR + moment) / p.yawInertia

            let braking = brakeF + brakeR > 0 || coasting
            var newVx = vx + vxDot * h
            if braking, newVx < 0 { newVx = 0 }
            vx = min(max(newVx, 0), p.topSpeedMps)
            var newVy = vy + vyDot * h
            var newR = yawRate + rDot * h

            // Below the blend speed, fade to the kinematic bicycle (no jitter at a standstill).
            let k = min(1, vx / p.lowSpeedBlendMps)
            if k < 1 {
                let rKin = vx * DMath.tan(deltaL) / p.wheelbase
                newR = k * newR + (1 - k) * rKin
                newVy = k * newVy + (1 - k) * (rKin * p.distRear)
            }
            vy = newVy
            yawRate = min(max(newR, -6), 6)

            accelLong += (fx / p.massKg - accelLong) * min(1, h / p.pitchTau)
            accelLat += (fy / p.massKg - accelLat) * min(1, h / p.rollTau)

            // Move: velocity in the world frame (forward and right axes), midpoint heading.
            let midYaw = car.pose.yaw + yawRate * h / 2
            let f = DMath.forward(yaw: midYaw), rt = DMath.right(yaw: midYaw)
            car.pose.position.x += (f.x * vx - rt.x * vy) * h
            car.pose.position.z += (f.y * vx - rt.y * vy) * h
            car.pose.yaw = DMath.wrap(car.pose.yaw + yawRate * h)
        }
        spinRatio = wheelSpinOut > 0 ? wheelSpinOut : -lockedOut
        return vx
    }

    /// Braking force an axle can put down, and how far it is over its limit (0 = within).
    private mutating func limitBrake(_ demand: Double, peak: Double, steering: Bool, p: HandlingParams,
                                     assists: AssistStrengths) -> (Double, Double) {
        let share = steering ? (1 - p.absKeepsLateral * p.absKeepsLateral).squareRoot() : 1
        let cap = 0.97 * peak * share
        guard demand > cap else { return (demand, 0) }
        let locked = min(1, demand / max(cap, 1) - 1)
        let lockForce = peak * p.slideGripFraction
        let force = lockForce + (cap - lockForce) * assists.abs
        if assists.abs > 0.01 { active.insert(.abs) }
        return (min(demand, force), locked * (1 - assists.abs))
    }

    @inline(__always) private func sign(_ x: Double) -> Double { x > 0 ? 1 : (x < 0 ? -1 : 0) }

    /// Lateral force fraction of the peak at slip angle `x` (>= 0): linear up to the peak, falling to the slide level.
    private func slipCurve(_ x: Double, peak: Double, p: HandlingParams) -> Double {
        if x <= peak { return x / peak }
        if x < p.slideSlip { return 1 - (1 - p.slideGripFraction) * (x - peak) / (p.slideSlip - peak) }
        return p.slideGripFraction
    }

    // MARK: Steering

    /// `|u|^1.625` with the sign of `u` (the designer's 1.6, from square roots only so it is exact everywhere).
    private func shape(_ u: Double) -> Double {
        let a = abs(u)
        let root = a.squareRoot()
        let r8 = root.squareRoot().squareRoot()
        return (u < 0 ? -1 : 1) * a * root * r8
    }

    /// Wheel angle (right positive) that reaches the tyres this tick.
    private mutating func steerWheel(steerIn: Double, vx: Double, handbrake: Bool, p: HandlingParams, assists: AssistStrengths,
                                     dt: Double) -> Double {
        let v2 = max(vx * vx, 0.01)
        // Wheel angle that asks for slightly more than the tyres give: the kinematic angle for the grip limit, times the
        // overdrive, plus the slip angle the tyres need at that limit (the designer's formula without that term never
        // reaches the limit: the front cannot reach its peak slip).
        // With the handbrake held the driver is flicking the tail out: twice the usual wheel angle at speed.
        let flick = handbrake && vx >= p.handbrakeMinSpeed ? p.handbrakeSteerBoost : 1.0
        let limit = min(p.steerLockRad, max(p.minSteerAtSpeedRad,
            (DMath.atan(p.wheelbase * p.gripG * DMath.standardGravity * p.lateralOverdrive / v2)
                + max(0, p.peakSlipFront - p.peakSlipRear)) * flick))
        let target = shape(min(max(steerIn, -1), 1)) * limit
        let towardsCentre = abs(target) < abs(wheelCommand) || target * wheelCommand < 0
        let rate = (towardsCentre ? p.returnRatePerSecond : p.lockRatePerSecond) * p.steerLockRad * dt
        wheelCommand += min(max(target - wheelCommand, -rate), rate)
        var wheel = wheelCommand

        // Steering assist: ease off the lock as the front tyre nears its peak slip angle.
        if assists.steering > 0.01, wheel * alphaFront > 0, abs(alphaFront) > p.peakSlipFront {
            let over = min(1, (abs(alphaFront) - p.peakSlipFront) / (0.5 * p.peakSlipFront))
            wheel *= 1 - assists.steering * 0.5 * over
            active.insert(.steering)
        }
        // Counter-steer assist: opposite lock while the rear slides, and a stronger own correction.
        if assists.counterSteer > 0.01, vx > 5, abs(alphaRear) > 1.1 * p.peakSlipRear, abs(alphaRear) > abs(alphaFront) {
            let beta = DMath.atan2(vy, vx)
            wheel += -beta * p.autoCounterSteer * assists.counterSteer
            if wheel * beta < 0 { wheel *= 1 + (p.counterSteerBoost - 1) * assists.counterSteer }
            wheel = min(max(wheel, -p.steerLockRad), p.steerLockRad)
            active.insert(.counterSteer)
        }
        return wheel
    }

    // MARK: Reverse (kinematic: 6 m/s at most)

    private mutating func reverseSpeed(_ speed: Double, throttle: Double, brake: Double, p: HandlingParams,
                                       dt: Double) -> Double {
        var s = speed
        if brake > 0 {
            s -= p.reverseAccelMps2 * brake * dt
        } else {
            s += p.brakeMps2 * dt                       // let go: roll to a stop
        }
        if throttle > 0 { s += p.brakeMps2 * throttle * dt }
        s = min(max(s, -p.maxReverseSpeedMps), 0)
        if s == 0, brake == 0 { reversing = false; reverseHoldSeconds = 0 }
        return s
    }

    private mutating func moveReversing(_ car: inout VehicleState, vx: Double, steerIn: Double, p: HandlingParams, dt: Double) {
        let target = shape(min(max(steerIn, -1), 1)) * p.steerLockRad
        let rate = p.lockRatePerSecond * p.steerLockRad * dt
        wheelCommand += min(max(target - wheelCommand, -rate), rate)
        let rKin = vx * DMath.tan(-wheelCommand) / p.wheelbase
        yawRate = rKin
        vy = rKin * p.distRear
        let f = DMath.forward(yaw: car.pose.yaw)
        car.pose.position.x += f.x * vx * dt
        car.pose.position.z += f.y * vx * dt
        car.pose.yaw = DMath.wrap(car.pose.yaw + rKin * dt)
        alphaFront = 0; alphaRear = 0
        wheelApplied = wheelCommand
    }

    // MARK: Published state

    private mutating func publish(_ car: inout VehicleState, vx: Double, throttle: Double, handbrake: Bool,
                                  p: HandlingParams, env: WheelEnvironment) {
        let speed = abs(vx)
        let slipRear = abs(alphaRear)
        if drifting { drifting = slipRear > p.driftExit && speed > p.driftMinSpeed }
        else { drifting = slipRear > p.driftEnter && speed > p.driftMinSpeed }
        let g = DMath.standardGravity
        var gear = 0
        var rpm = p.idleRpm
        if reversing {
            gear = -1
            rpm = p.idleRpm + min(abs(vx) / 6, 1) * 2000
        } else if let box = gearbox, speed > 0.3 || throttle > 0 {
            gear = box.gear
            rpm = box.rpm
        } else if let box = gearbox {
            rpm = box.rpm
        }
        car.steerAngle = wheelApplied
        state = VehicleDynamicsState(
            forwardMps: vx, lateralMps: -vy, yawRate: yawRate,
            slipAngleFront: -alphaFront, slipAngleRear: -alphaRear,
            loadTransferLongitudinal: -accelLong * p.cgHeight / p.wheelbase / g,
            loadTransferLateral: min(max(accelLat * p.cgHeight / p.trackWidth / g, -0.5), 0.5),
            wheelSpin: spinRatio, gear: gear, rpm: rpm, surfaceFront: env.surfaceFront, surfaceRear: env.surfaceRear,
            isDrifting: drifting, assistsActive: active, handbrakeEngaged: handbrake, verticalMps: verticalMps,
            kerbStrike: kerbStrikeThisTick, wheelSurfaces: env.wheels)
        car.dynamics = state
    }

    // MARK: Events from the driver

    /// A crash or wreck: assists act at full strength for `postCrashFullAssistSeconds`.
    mutating func noteCrash(seconds: Double) { assistBoostLeft = seconds }

    /// Resets the motion state (respawn, teleport) but keeps the gearbox.
    mutating func stop() {
        reversing = false
        reverseHoldSeconds = 0
        vy = 0; yawRate = 0; wheelCommand = 0; wheelApplied = 0; alphaFront = 0; alphaRear = 0
        accelLong = 0; accelLat = 0; brakeRamp = 0; handbrakeFactor = 1; spinRatio = 0; drifting = false
        assistBoostLeft = 0; verticalMps = 0
        gearbox?.reset()
    }

    /// Test seam and respawn: the car was put somewhere with a given forward speed; drop any slide.
    mutating func settle() { vy = 0; yawRate = 0; alphaFront = 0; alphaRear = 0 }

    /// Friction of a blocked car against a wall: sideways slide and spin fade.
    mutating func scrub(_ factor: Double) { vy *= factor; yawRate *= factor }

    /// Guided along a funnel kerb: no sideways slide or spin is left over.
    mutating func guideAlong(_ car: inout VehicleState) { vy = 0; yawRate = 0 }

    // MARK: Impulses

    /// Applies a plan-view collision impulse to the car. `point` is the world contact point, `normal` points from the
    /// car into the obstacle, `other` is the obstacle's world velocity (zero for a wall) and `otherMass` its mass
    /// (nil = immovable). Returns the closing speed along the normal before the impulse (0 when separating).
    mutating func applyImpulse(_ car: inout VehicleState, at point: Vec2, normal: Vec2, otherVelocity: Vec2,
                               otherMass: Double?, restitution: Double, friction: Double, p: HandlingParams) -> Double {
        let f = DMath.forward(yaw: car.pose.yaw), rt = DMath.right(yaw: car.pose.yaw)
        func toBody(_ v: Vec2) -> (x: Double, y: Double) { (dot(v, f), -dot(v, rt)) }
        let arm = toBody(point - Plan.xz(car.pose.position))
        let n = toBody(normal)
        let o = toBody(otherVelocity)
        let vx = car.speedMps
        // Velocity of the contact point on the car, minus the obstacle's velocity.
        let relX = vx - yawRate * arm.y - o.x
        let relY = vy + yawRate * arm.x - o.y
        let closing = relX * n.x + relY * n.y
        guard closing > 0 else { return 0 }
        let rn = arm.x * n.y - arm.y * n.x
        var inverseMass = 1 / p.massKg + rn * rn / p.yawInertia
        if let m2 = otherMass { inverseMass += 1 / m2 }
        let jn = (1 + restitution) * closing / inverseMass
        // Friction along the contact tangent, limited by the Coulomb cone.
        let t = (x: -n.y, y: n.x)
        let slideSpeed = relX * t.x + relY * t.y
        let rt2 = arm.x * t.y - arm.y * t.x
        var inverseMassT = 1 / p.massKg + rt2 * rt2 / p.yawInertia
        if let m2 = otherMass { inverseMassT += 1 / m2 }
        let jt = min(max(-slideSpeed / inverseMassT, -friction * jn), friction * jn)
        let px = -jn * n.x + jt * t.x
        let py = -jn * n.y + jt * t.y
        car.speedMps = vx + px / p.massKg
        vy += py / p.massKg
        yawRate += (arm.x * py - arm.y * px) / p.yawInertia
        yawRate = min(max(yawRate, -p.maxYawAfterImpact), p.maxYawAfterImpact)
        return closing
    }
}
