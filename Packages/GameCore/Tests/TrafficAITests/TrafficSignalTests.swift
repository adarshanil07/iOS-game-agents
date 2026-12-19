// Owner: gameplay-engineer (T-024b). R-TRF-4 (obeys signals), R-TRF-8, R-TRF-9, R-TRF-10.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

@Suite struct TrafficSignalTests {
    /// Within spawnAheadMax of the stationary player, which despawns unseen cars further ahead (R-TRF-2).
    static let stopLine = 1300.0
    static let signal = SignalID("sig1")

    func harness(aspect: SignalState.Aspect, lanes: Int = 1, _ edit: (inout TrafficTuning) -> Void = { _ in }) throws -> DualHarness {
        let t = try realTrafficTuning { $0.noLaneChanges(); $0.densityVehiclesPerLaneKm["primary"] = 30; $0.spawnBehindMetres = 0; edit(&$0) }
        var road = DualRoad(laneCount: lanes, oncomingLaneCount: 1)
        road.signals[DualRoad.main] = (Self.signal, Self.stopLine)
        var h = try DualHarness(tuning: t, road: road, opposing: false, playerDistance: 1000, playerSpeed: 0, playerLane: 0)
        h.signals = [SignalState(id: Self.signal, aspect: aspect, secondsInAspect: 0)]
        return h
    }

    /// Steps `ticks` and returns the cars that were spawned short of the stop line (cars spawned beyond it never see it).
    func runCollectingBehindLine(_ h: inout DualHarness, ticks: Int) -> Set<VehicleID> {
        var ids: Set<VehicleID> = []
        for _ in 0..<ticks {
            for case .vehicleSpawned(let id) in h.step() {
                if let v = h.director.vehicles.first(where: { $0.id == id }), front(v, h) < Self.stopLine - 1 { ids.insert(id) }
            }
        }
        return ids
    }

    func front(_ v: VehicleState, _ h: DualHarness) -> Double { h.distance(of: v) + v.size.x / 2 }

    @Test func trafficStopsBehindARedSignalAndQueues() throws {
        var h = try harness(aspect: .red)
        var stopped = 0
        let approaching = runCollectingBehindLine(&h, ticks: 7200)
        for v in h.director.vehicles where approaching.contains(v.id) {
            #expect(front(v, h) <= Self.stopLine, "car front \(front(v, h)) crossed the red line at \(Self.stopLine)")
            if v.speedMps < 0.01 { stopped += 1 }
        }
        #expect(stopped >= 2, "several cars wait in a queue")
        let queue = h.director.vehicles.filter { approaching.contains($0.id) }.sorted { h.distance(of: $0) > h.distance(of: $1) }
        let first = try #require(queue.first)
        #expect(Self.stopLine - front(first, h) >= 0 && Self.stopLine - front(first, h) < 8, "head of queue waits at the line: front \(front(first, h)) speed \(first.speedMps) all \(h.director.vehicles.map { h.distance(of: $0) })")
    }

    @Test func redAmberAlsoStops() throws {
        var h = try harness(aspect: .redAmber)
        let approaching = runCollectingBehindLine(&h, ticks: 7200)
        #expect(h.director.vehicles.filter { approaching.contains($0.id) }.allSatisfy { front($0, h) <= Self.stopLine })
        #expect(h.director.vehicles.contains { $0.speedMps < 0.01 })
    }

    @Test func trafficMovesOffWhenTheSignalTurnsGreen() throws {
        var h = try harness(aspect: .red)
        for _ in 0..<7200 { h.step() }
        let head = try #require(h.director.vehicles.filter { front($0, h) <= Self.stopLine && h.distance(of: $0) > h.playerDistance }.max { h.distance(of: $0) < h.distance(of: $1) })
        #expect(head.speedMps < 0.01)
        h.signals = [SignalState(id: Self.signal, aspect: .green, secondsInAspect: 0)]
        var passed = false
        for _ in 0..<(60 * 10) { h.step(); if let v = h.director.vehicles.first(where: { $0.id == head.id }), front(v, h) > Self.stopLine { passed = true } }
        #expect(passed, "the head car drives through on green")
    }

    @Test func amberStopsOnlyWhenTheCarCanStopComfortably() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        let brake = t.following.comfortableBrakeMps2
        var road = DualRoad(laneCount: 1, oncomingLaneCount: 1)
        road.signals[DualRoad.main] = (Self.signal, Self.stopLine)
        let director = try TrafficDirector(tuning: t, mphToMps: mphToMps)
        let world = testTickWith(road: road, signals: [SignalState(id: Self.signal, aspect: .amber, secondsInAspect: 0)])
        let config = try #require(director.config)
        func car(distance: Double, speed: Double) -> TrafficCar {
            var c = TrafficCar(state: VehicleState(id: VehicleID(5), kind: .traffic(type: "hatchback"), pose: Pose(position: .zero, yaw: 0),
                                                   speedMps: speed, steerAngle: 0, lane: nil, indicator: .none, lights: [], spinning: false,
                                                   size: Vec3(4, 1.8, 1.5)),
                               road: DualRoad.main, lane: 0, distance: distance, jitter: 0)
            director.refreshStop(&c, world)
            return c
        }
        let v = 20.0
        let stoppingDistance = v * v / (2 * brake)
        #expect(director.gapToRedSignal(of: car(distance: Self.stopLine - stoppingDistance - 10, speed: v), world, config: config) != nil,
                "far enough back: stops on amber")
        #expect(director.gapToRedSignal(of: car(distance: Self.stopLine - stoppingDistance + 15, speed: v), world, config: config) == nil,
                "too close to stop comfortably: goes through")
    }

    @Test func aCarAlreadyPastTheLineIgnoresTheSignal() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        var road = DualRoad(laneCount: 1, oncomingLaneCount: 1)
        road.signals[DualRoad.main] = (Self.signal, Self.stopLine)
        let director = try TrafficDirector(tuning: t, mphToMps: mphToMps)
        let world = testTickWith(road: road, signals: [SignalState(id: Self.signal, aspect: .red, secondsInAspect: 0)])
        let config = try #require(director.config)
        var c = TrafficCar(state: VehicleState(id: VehicleID(5), kind: .traffic(type: "hatchback"), pose: Pose(position: .zero, yaw: 0),
                                               speedMps: 10, steerAngle: 0, lane: nil, indicator: .none, lights: [], spinning: false,
                                               size: Vec3(4, 1.8, 1.5)),
                           road: DualRoad.main, lane: 0, distance: Self.stopLine + 5, jitter: 0)
        director.refreshStop(&c, world)
        #expect(director.gapToRedSignal(of: c, world, config: config) == nil)
        c.distance = Self.stopLine - 40
        #expect(director.gapToRedSignal(of: c, world, config: config) != nil)
    }

    @Test func trafficOnTheOpposingRoadObeysItsSignalToo() throws {
        let t = try realTrafficTuning { $0.noLaneChanges(); $0.densityVehiclesPerLaneKm["primary"] = 30 }
        var road = DualRoad(laneCount: 1, oncomingLaneCount: 1)
        let line = 1000.0   // level with the player (z = -19000 is distance 1000 on the 20 km oncoming road); cars come from smaller distances
        road.signals[DualRoad.oncoming] = (SignalID("sigO"), line)
        var h = try DualHarness(tuning: t, road: road, playerDistance: 19_000 - 500 + 500, playerSpeed: 0, playerLane: 0)
        h.signals = [SignalState(id: SignalID("sigO"), aspect: .red, secondsInAspect: 0)]
        for _ in 0..<7200 { h.step() }
        let oncoming = h.director.vehicles.filter { h.isOncoming($0) && h.distance(of: $0) < line + 60 }
        #expect(!oncoming.isEmpty)
        for v in oncoming { #expect(h.distance(of: v) + v.size.x / 2 <= line + 0.01, "oncoming car crossed its red line") }
        #expect(oncoming.contains { $0.speedMps < 0.01 })
    }

    // MARK: R-TRF-9, R-TRF-10, R-TRF-8

    @Test func trafficSpeedsUpAtAccelMps2() throws {
        var h = try harness(aspect: .red) { $0.densityVehiclesPerLaneKm["primary"] = 10 }
        for _ in 0..<7200 { h.step() }
        let head = try #require(h.director.vehicles.filter { front($0, h) <= Self.stopLine && h.distance(of: $0) > h.playerDistance }.max { h.distance(of: $0) < h.distance(of: $1) })
        #expect(head.speedMps < 0.01)
        let accel = try realTrafficTuning().following.accelMps2
        h.signals = [SignalState(id: Self.signal, aspect: .green, secondsInAspect: 0)]
        for _ in 0..<300 { h.step() }
        let after = try #require(h.director.vehicles.first { $0.id == head.id })
        #expect(abs(after.speedMps - accel * 5) <= accel * h.dt + 1e-9, "speed after 5 s: \(after.speedMps) head \(head.speedMps) dist \(h.distance(of: after))")
    }

    @Test func accelerationIsCappedForEveryCar() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        var h = try Harness(tuning: t, playerSpeed: 20)
        var last: [VehicleID: Double] = [:]
        var checked = 0
        for _ in 0..<3000 {
            h.step()
            for v in h.director.vehicles {
                if let before = last[v.id] { #expect(v.speedMps - before <= t.following.accelMps2 * h.dt + 1e-9); checked += 1 }
                last[v.id] = v.speedMps
            }
        }
        #expect(checked > 1000)
    }

    @Test func reportedLaneSwitchesAtTheConfiguredOwnershipThreshold() throws {
        for threshold in [0.25, 0.8] {
            let t = try realTrafficTuning { $0.laneChange.chancePer10Seconds = 600; $0.densityVehiclesPerLaneKm["primary"] = 2
                $0.laneChange.laneOwnershipThreshold = threshold }
            var h = try Harness(tuning: t, playerSpeed: 30)
            var moveStart: [VehicleID: Double] = [:], lane: [VehicleID: Int] = [:], x0: [VehicleID: Double] = [:]
            var fractions: [Double] = []
            var switched: Set<VehicleID> = []
            var elapsed = 0.0
            for _ in 0..<4800 {
                h.step(); elapsed += h.dt
                for v in h.director.vehicles {
                    if let l = lane[v.id], l != h.laneIndex(of: v), let start = moveStart[v.id] {
                        fractions.append((elapsed - start) / t.laneChange.durationSeconds); moveStart[v.id] = nil; switched.insert(v.id)
                    }
                    lane[v.id] = h.laneIndex(of: v)
                    if v.indicator == .none { x0[v.id] = v.pose.position.x; moveStart[v.id] = nil; switched.remove(v.id) }
                    else if moveStart[v.id] == nil, !switched.contains(v.id), let x = x0[v.id], abs(v.pose.position.x - x) > 1e-6 { moveStart[v.id] = elapsed - h.dt }
                }
            }
            #expect(fractions.count >= 3, "need lane changes to measure")
            for f in fractions { #expect(abs(f - threshold) < 3 * h.dt / t.laneChange.durationSeconds + 0.02, "switched at \(f), wanted \(threshold) all \(fractions)") }
        }
    }

    @Test func spawnedVehiclesHaveTheSizeFromTheTuningFile() throws {
        let t = try realTrafficTuning { $0.noLaneChanges(); $0.sizesMetres?["hatchback"] = [4.2, 1.7, 1.4] }
        var h = try Harness(tuning: t, playerSpeed: 30)
        var hatchbacks = 0
        for _ in 0..<3000 {
            h.step()
            for v in h.director.vehicles where trafficType(v) == "hatchback" {
                #expect(v.size == Vec3(4.2, 1.7, 1.4)); hatchbacks += 1
            }
        }
        #expect(hatchbacks > 0)
    }

    @Test func missingSizeOrBadTuningFailsClosed() throws {
        let t = try realTrafficTuning()
        var noSize = t; noSize.sizesMetres?["bus"] = nil
        #expect(throws: DataError.self) { try TrafficDirector(tuning: noSize, mphToMps: mphToMps) }
        var noSizes = t; noSizes.sizesMetres = nil
        #expect(throws: DataError.self) { try TrafficDirector(tuning: noSizes, mphToMps: mphToMps) }
        var badAccel = t; badAccel.following.accelMps2 = 0
        #expect(throws: DataError.self) { try TrafficDirector(tuning: badAccel, mphToMps: mphToMps) }
        var badThreshold = t; badThreshold.laneChange.laneOwnershipThreshold = 1.5
        #expect(throws: DataError.self) { try TrafficDirector(tuning: badThreshold, mphToMps: mphToMps) }
    }
}

func testTickWith(road: DualRoad, signals: [SignalState]) -> WorldTick {
    let player = testPlayer(at: Vec3(0, 0, -100))
    return WorldTick(tick: 0, dt: TickRate.standard.dt, mode: .timeTrial, clock: GameClock(weekday: 2, secondsSinceMidnight: 50_400),
                     road: road, player: player, previousPlayer: player,
                     view: ViewCone(apex: player.pose.position, yaw: 0, halfAngleRadians: 0.6, rangeMetres: 100), signals: signals)
}
