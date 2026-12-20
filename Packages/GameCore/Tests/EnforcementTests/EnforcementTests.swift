// Owner: gameplay-engineer (T-025). Fixed speed cameras, GDD 4.6.
import Testing
import CoreContracts
import CoreTestSupport
@testable import Enforcement

@Suite struct EnforcementTests {
    let rngSeed: UInt64 = 5

    // MARK: Tolerance

    @Test func toleranceLimit50OffenceAbove57Mph() throws {
        let tuning = try realTuning()
        #expect(abs(tuning.offenceThresholdMph(limitMph: 50) - 57) < 1e-9)
        #expect(abs(tuning.offenceThresholdMph(limitMph: 30) - 35) < 1e-9)
    }

    @Test func at56point9MphTheCameraDoesNotFlashOrTicket() throws {
        let cam = fixedCamera()
        var rng = SeededGenerator.stream(.enforcement, seed: rngSeed)
        var enforcer = try makeEnforcer([cam])
        let events = drive(&enforcer, cameras: [cam], from: 400, to: 520, mph: 56.9, rng: &rng)
        #expect(events.flashes.isEmpty)
        #expect(events.tickets.isEmpty)
        #expect(events.legalPasses == [cam.id])
    }

    @Test func at57point1MphTheCameraFlashesAndTickets() throws {
        let cam = fixedCamera()
        var rng = SeededGenerator.stream(.enforcement, seed: rngSeed)
        var enforcer = try makeEnforcer([cam])
        let events = drive(&enforcer, cameras: [cam], from: 400, to: 520, mph: 57.1, rng: &rng)
        #expect(events.flashes == [cam.id])
        #expect(events.tickets.count == 1)
        #expect(events.legalPasses.isEmpty)
        if case .ticket(let id, let offence) = events.tickets[0].reason { #expect(id == cam.id); #expect(offence == .speeding) }
    }

    // MARK: Trigger line

    @Test func triggersWhenTheCarsFrontCrossesTheLineNotBefore() throws {
        let cam = fixedCamera(at: 500)
        var rng = SeededGenerator.stream(.enforcement, seed: rngSeed)
        var enforcer = try makeEnforcer([cam])
        // Centre at 497 m: front (1.95 m ahead) is at 498.95 m, still short of the line.
        let before = drive(&enforcer, cameras: [cam], from: 490, to: 497, mph: 70, rng: &rng)
        #expect(before.flashes.isEmpty)
        // Centre reaches 498.1 m, so the front passes 500 m on the next 1 m step.
        let after = drive(&enforcer, cameras: [cam], from: 497, to: 499, mph: 70, rng: &rng)
        #expect(after.flashes == [cam.id])
    }

    @Test func maxTicketsPerPassIsOne() throws {
        let cam = fixedCamera()
        var rng = SeededGenerator.stream(.enforcement, seed: rngSeed)
        var enforcer = try makeEnforcer([cam])
        var events = drive(&enforcer, cameras: [cam], from: 450, to: 550, mph: 70, rng: &rng)
        events += drive(&enforcer, cameras: [cam], from: 550, to: 450, mph: 70, rng: &rng)   // reverse over the line
        events += drive(&enforcer, cameras: [cam], from: 450, to: 550, mph: 70, rng: &rng)   // and again, same pass
        #expect(events.tickets.count == 1)
    }

    @Test func aNewPassAfterDrivingBackBeyondTheWarningDistanceCanTicketAgain() throws {
        let cam = fixedCamera()
        var rng = SeededGenerator.stream(.enforcement, seed: rngSeed)
        var enforcer = try makeEnforcer([cam])
        var events = drive(&enforcer, cameras: [cam], from: 450, to: 550, mph: 70, rng: &rng)
        events += drive(&enforcer, cameras: [cam], from: 550, to: 100, mph: 30, rng: &rng)
        events += drive(&enforcer, cameras: [cam], from: 100, to: 550, mph: 70, rng: &rng)
        #expect(events.tickets.count == 2)
    }

    @Test func ticketCarriesTheModeEffectFromTuning() throws {
        let cam = fixedCamera()
        let tuning = try realTuning()
        for mode in GameMode.allCases {
            var rng = SeededGenerator.stream(.enforcement, seed: rngSeed)
            var enforcer = try makeEnforcer([cam])
            let events = drive(&enforcer, cameras: [cam], from: 450, to: 520, mph: 70, mode: mode, rng: &rng)
            let effect = try #require(tuning.ticketEffectByMode[mode.rawValue])
            #expect(events.tickets.first?.timeSeconds == effect.timePenaltySeconds)
            #expect(events.tickets.first?.coinFine == effect.coinFine)
        }
        #expect((tuning.ticketEffectByMode["timeTrial"]?.timePenaltySeconds ?? 0) > 0)
    }

    // MARK: Warning and beeps

    @Test func warningShowsWithinWarningDistanceAndBeepsOncePerBeepDistance() throws {
        let cam = fixedCamera(at: 1000)
        var rng = SeededGenerator.stream(.enforcement, seed: rngSeed)
        var enforcer = try makeEnforcer([cam])
        let events = drive(&enforcer, cameras: [cam], from: 500, to: 900, mph: 40, rng: &rng)
        let tuning = try realTuning()
        let warnings = events.warnings
        #expect(!warnings.isEmpty)
        #expect(warnings.allSatisfy { $0.distanceMetres <= tuning.warning.hudWarningDistanceMetres && $0.distanceMetres > 0 })
        #expect(warnings.allSatisfy { $0.camera == cam.id && $0.type == .fixedSpeed && $0.limitMph == 50 })
        #expect(events.beeps == tuning.warning.beepAtDistancesMetres)
        // First warning appears at about 300 m: centre at 700.. front 1.95 m ahead.
        #expect(abs(warnings[0].distanceMetres - tuning.warning.hudWarningDistanceMetres) < 2)
    }

    @Test func noWarningFartherThanTheWarningDistance() throws {
        let cam = fixedCamera(at: 1000)
        var rng = SeededGenerator.stream(.enforcement, seed: rngSeed)
        var enforcer = try makeEnforcer([cam])
        let events = drive(&enforcer, cameras: [cam], from: 100, to: 600, mph: 40, rng: &rng)
        #expect(events.warnings.isEmpty)
        #expect(events.beeps.isEmpty)
    }

    // MARK: Carriageway

    @Test func aCameraOnTheOtherCarriagewayNeverWarnsFlashesOrTicketsThePlayer() throws {
        let opposite = fixedCamera("r1s1_cam1", at: 500, road: "eastbound")
        var rng = SeededGenerator.stream(.enforcement, seed: rngSeed)
        var enforcer = try makeEnforcer([opposite])
        let events = drive(&enforcer, cameras: [opposite], from: 100, to: 700, mph: 90, rng: &rng)
        #expect(events.isEmpty)
    }

    @Test func otherCameraTypesProduceNoEventsYet() throws {
        var red = fixedCamera("red", at: 500)
        red.type = .redLight
        var rng = SeededGenerator.stream(.enforcement, seed: rngSeed)
        var enforcer = try makeEnforcer([red])
        let events = drive(&enforcer, cameras: [red], from: 100, to: 700, mph: 90, rng: &rng)
        #expect(events.isEmpty)
    }

    // MARK: AI traffic

    @Test func aCameraOnTheOtherCarriagewayFlashesSpeedingAITrafficOnly() throws {
        let opposite = fixedCamera("r1s1_cam1", at: 500, road: "eastbound")
        var rng = SeededGenerator.stream(.enforcement, seed: rngSeed)
        var enforcer = try makeEnforcer([opposite])
        let road = StraightRoad(cameras: [opposite])
        func car(id: UInt32, z: Double, mph: Double) -> VehicleState {
            VehicleState(id: VehicleID(id), kind: .traffic(type: "hatchback"), pose: Pose(position: Vec3(4, 0, -z), yaw: 0),
                         speedMps: mph * mphToMps, steerAngle: 0, lane: nil, indicator: .none, lights: [], spinning: false,
                         size: Vec3(4, 1.8, 1.5))
        }
        var flashed = 0
        for (id, mph, z0) in [(UInt32(7), 40.0, 480.0), (8, 70.0, 480.0)] {
            for z in stride(from: z0, to: z0 + 40, by: 1) {
                enforcer.updateTraffic([car(id: id, z: z, mph: mph)])
                _ = enforcer.step(testTick(road: road, player: testPlayer(at: Vec3(0, 0, 0))), police: [], rng: &rng)
                flashed += enforcer.trafficFlashes.count
            }
            #expect(flashed == (mph > 60 ? 1 : 0))
        }
    }

    // MARK: Tuning

    @Test func tuningFileDecodesAndRejectsMissingModeEffects() throws {
        let tuning = try realTuning()
        try tuning.validate()
        #expect(tuning.fixedSpeed.maxTicketsPerPass == 1)
        var broken = tuning
        broken.ticketEffectByMode["freeRoam"] = nil
        #expect(throws: DataError.self) { try broken.validate() }
    }
}
