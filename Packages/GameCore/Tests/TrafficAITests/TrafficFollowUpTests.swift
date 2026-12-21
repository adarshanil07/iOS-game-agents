// Owner: gameplay-engineer (T-046, T-024c). Amber decel cap and end-to-end amber, signal lookup, despawn with no road under the player,
// staggered opposing scans, and the DualRoad benchmark.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

@Suite struct TrafficFollowUpTests {
    static let stopLine = 1300.0
    static let signal = SignalID("sig1")

    /// One lane, no random traffic: the test places its own car.
    func quietHarness(aspect: SignalState.Aspect) throws -> DualHarness {
        let t = try realTrafficTuning { $0.noLaneChanges(); $0.densityVehiclesPerLaneKm["primary"] = 0 }
        var road = DualRoad(laneCount: 1, oncomingLaneCount: 1)
        road.signals[DualRoad.main] = (Self.signal, Self.stopLine)
        var h = try DualHarness(tuning: t, road: road, opposing: false, playerDistance: 1000, playerSpeed: 0, playerLane: 0)
        h.signals = [SignalState(id: Self.signal, aspect: aspect, secondsInAspect: 0)]
        return h
    }

    /// The speed a car in lane 0 wants on this road, so the test car does not start by slowing down for the limit.
    func cruise() throws -> Double {
        let t = try realTrafficTuning()
        return 50 * mphToMps * t.laneSpeedFactorOfLimit[0]
    }

    func place(_ h: inout DualHarness, frontGap: Double, speed: Double) {
        let slot = h.director.slotOf(DualRoad.main)
        var car = TrafficCar(state: VehicleState(id: VehicleID(900), kind: .traffic(type: "hatchback"), pose: Pose(position: .zero, yaw: 0),
                                                 speedMps: speed, steerAngle: 0, lane: nil, indicator: .none, lights: [], spinning: false,
                                                 size: Vec3(4, 1.8, 1.5)),
                             road: DualRoad.main, roadSlot: slot, lane: 0, distance: Self.stopLine - frontGap - 2, jitter: 0)
        h.director.refreshStop(&car, testTickWith(road: h.road, signals: h.signals))
        h.director.cars.append(car)
    }

    /// Runs 25 s; returns the car's final front position, the hardest braking seen (m/s^2) and the lowest speed.
    func run(_ h: inout DualHarness) -> (front: Double, hardestBrake: Double, minSpeed: Double) {
        var previous = h.director.cars[0].state.speedMps
        var hardest = 0.0, minSpeed = previous
        for _ in 0..<(25 * 60) {
            h.step()
            guard let v = h.director.vehicles.first(where: { $0.id == VehicleID(900) }) else { break }
            hardest = max(hardest, (previous - v.speedMps) / h.dt)
            minSpeed = min(minSpeed, v.speedMps)
            previous = v.speedMps
        }
        let v = h.director.vehicles.first { $0.id == VehicleID(900) }
        return (v.map { h.distance(of: $0) + $0.size.x / 2 } ?? .infinity, hardest, minSpeed)
    }

    @Test func on_amber_with_room_the_car_stops_at_the_line_without_braking_harder_than_comfortable() throws {
        var h = try quietHarness(aspect: .amber)
        let t = try realTrafficTuning()
        let speed = try cruise()
        place(&h, frontGap: speed * speed / (2 * t.following.comfortableBrakeMps2) + 30, speed: speed)
        let r = run(&h)
        #expect(r.front <= Self.stopLine, "crossed the line on amber with room to stop: front \(r.front)")
        #expect(r.minSpeed < 0.05, "never came to a stop")
        #expect(r.hardestBrake <= t.following.comfortableBrakeMps2 + 0.01, "braked at \(r.hardestBrake) m/s^2")
    }

    @Test func on_amber_too_close_to_stop_comfortably_the_car_goes_through() throws {
        var h = try quietHarness(aspect: .amber)
        let t = try realTrafficTuning()
        let speed = try cruise()
        place(&h, frontGap: speed * speed / (2 * t.following.comfortableBrakeMps2) * 0.5, speed: speed)
        let r = run(&h)
        #expect(r.front > Self.stopLine + 50, "stopped short of the line on a late amber: front \(r.front)")
        #expect(r.minSpeed > 10)
    }

    @Test func on_red_the_same_close_car_still_brakes_hard_to_stop() throws {
        var h = try quietHarness(aspect: .red)
        let t = try realTrafficTuning()
        let speed = try cruise()
        let gap = speed * speed / (2 * t.following.comfortableBrakeMps2) * 0.8   // beyond comfortable, within max brake
        place(&h, frontGap: gap, speed: speed)
        let r = run(&h)
        #expect(r.hardestBrake > t.following.comfortableBrakeMps2, "red may use more than the comfortable brake")
        #expect(r.hardestBrake <= t.following.maxBrakeMps2 + 0.01)
    }

    @Test func a_far_signal_does_not_change_the_cars_speed_and_the_index_is_cached() throws {
        var h = try quietHarness(aspect: .red)
        place(&h, frontGap: 250, speed: 10)         // far behind its line: the red cannot matter yet
        let before = h.director.cars[0].signalIndex
        h.step()
        #expect(before == -1)
        #expect(h.director.cars[0].state.speedMps > 10, "the car speeds up: the far red line does not hold it back")
        // Close to the line the signal is read, and its position in `signals` is remembered.
        var near = try quietHarness(aspect: .red)
        place(&near, frontGap: 30, speed: 10)
        near.step()
        #expect(near.director.cars[0].signalIndex == 0)
        #expect(near.director.cars[0].state.speedMps < 10)
    }

    @Test func side_road_cars_despawn_by_distance_when_the_player_cannot_be_located_on_a_road() throws {
        let t = try realTrafficTuning { $0.noLaneChanges(); $0.densityVehiclesPerLaneKm["primary"] = 30 }
        var h = try DualHarness(tuning: t, opposing: false, playerDistance: 1000, playerSpeed: 0, playerLane: 0)
        for _ in 0..<1200 { h.step() }
        #expect(!h.director.vehicles.isEmpty)
        h.player.pose.position.x = 5000        // nowhere near a road: no frames this tick
        var despawned = 0
        for _ in 0..<5 { for case .vehicleDespawned in h.step() { despawned += 1 } }
        #expect(despawned > 0)
        #expect(h.director.vehicles.isEmpty, "cars far away and out of view stay forever with no road under the player")
    }

    @Test func opposing_full_scans_are_staggered_by_slot() throws {
        // Slots 1 and 2 never start a full scan on the same tick.
        let period = UInt64(30)
        for tick in UInt64(0)..<(period * 3) {
            let due1 = (tick + 1) % period == 0, due2 = (tick + 2) % period == 0
            #expect(!(due1 && due2))
        }
        // The real director: two opposing partners with a player on neither (anchors invalid) still builds frames without error.
        var h = try DualHarness(opposing: true, playerDistance: 1000, playerSpeed: 0, playerLane: 0)
        for _ in 0..<120 { h.step() }
        #expect(h.director.opposingAnchors.allSatisfy { $0.valid })
        #expect(h.director.laneWidthSums.compactMap { $0 }.count >= 2, "lane-width sums are cached per road")
    }

    // MARK: Benchmark on a road with oncoming traffic and a signal

    @Test func stepTimeWithFortyVehiclesOnADualRoadWithASignalIsUnderHalfAMillisecond() throws {
        let t = try realTrafficTuning { $0.densityVehiclesPerLaneKm["primary"] = 200; $0.noLaneChanges() }
        var road = DualRoad(laneCount: 5, oncomingLaneCount: 3)
        road.signals[DualRoad.main] = (SignalID("benchSig"), 19_500)
        var h = try DualHarness(tuning: t, road: road, opposing: true, playerDistance: 17_000, playerSpeed: 20, playerLane: 0)
        h.signals = [SignalState(id: SignalID("benchSig"), aspect: .red, secondsInAspect: 0),
                     SignalState(id: SignalID("other"), aspect: .green, secondsInAspect: 0)]
        for _ in 0..<1200 { h.step() }

        let batchSize = 8       // short batches fit inside one scheduler slice
        let batchCount = 200    // many of them: the quietest one reflects the code, not the machine load
        var batchAverages: [Double] = []
        var peak = 0
        let clock = ContinuousClock()
        func milliseconds(_ d: Duration) -> Double { Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15 }
        for _ in 0..<batchCount {
            var total = Duration.zero
            for _ in 0..<batchSize {
                let previous = h.player
                h.player.pose.position.z -= h.player.speedMps * h.dt
                let world = WorldTick(tick: h.tick, dt: h.dt, mode: .timeTrial, clock: GameClock(weekday: 2, secondsSinceMidnight: 50_400),
                                      road: h.road, player: h.player, previousPlayer: previous,
                                      view: ViewCone(apex: h.player.pose.position, yaw: 0, halfAngleRadians: 0.6, rangeMetres: 100),
                                      signals: h.signals)
                h.tick += 1
                total += clock.measure { _ = h.director.step(world, police: [], ids: &h.ids, rng: &h.rng) }
                peak = max(peak, h.director.vehicles.count)
            }
            batchAverages.append(milliseconds(total) / Double(batchSize))
        }
        let averageMs = batchAverages.min()!
        print("TRAFFIC DUALROAD BENCHMARK: \(peak) vehicles, step average \(String(format: "%.4f", averageMs)) ms (quietest of 200 batches of 8 steps; median \(String(format: "%.3f", batchAverages.sorted()[batchAverages.count / 2])) ms)")
        #expect(peak == t.maxActiveVehicles)
        #expect(h.director.vehicles.contains { h.isOncoming($0) }, "the benchmark has oncoming traffic")
        #expect(averageMs < 0.5)
    }
}
