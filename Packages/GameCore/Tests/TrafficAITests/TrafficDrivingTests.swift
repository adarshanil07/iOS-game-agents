// Owner: gameplay-engineer (T-024). R-TRF-4, R-TRF-5, R-TRF-6 on a StraightRoad.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

@Suite struct TrafficDrivingTests {
    // MARK: Speeds (R-TRF-4)

    @Test func spawnSpeedIsLaneFactorTimesLimitWithinJitter() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        let road = StraightRoad(lengthMetres: 20_000)
        let limit = Double(road.limitMph) * mphToMps
        var h = try Harness(tuning: t, road: road, playerSpeed: 30)
        var byLane: [Int: [Double]] = [:]
        for _ in 0..<6000 {
            for case .vehicleSpawned(let id) in h.step() {
                let v = try #require(h.director.vehicles.first { $0.id == id })
                let lane = h.laneIndex(of: v)
                let base = limit * t.laneSpeedFactorOfLimit[lane]
                let j = t.perVehicleSpeedJitterFraction
                #expect(v.speedMps >= base * (1 - j) - 1e-9 && v.speedMps <= base * (1 + j) + 1e-9,
                        "lane \(lane) speed \(v.speedMps) outside \(base) +-\(j * 100)%")
                byLane[lane, default: []].append(v.speedMps / base)
            }
        }
        #expect(byLane.keys.sorted() == [0, 1, 2])
        for ratios in byLane.values {
            #expect(ratios.count > 15)
            #expect((ratios.max()! - ratios.min()!) > t.perVehicleSpeedJitterFraction, "jitter must actually vary the speeds")
            #expect(abs(ratios.reduce(0, +) / Double(ratios.count) - 1) < t.perVehicleSpeedJitterFraction / 2)
        }
    }

    @Test func laneZeroIsSlowerThanLaneTwoOnAverage() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        var h = try Harness(tuning: t, playerSpeed: 30)
        var speeds: [Int: [Double]] = [:]
        for _ in 0..<3000 { h.step(); for v in h.director.vehicles { speeds[h.laneIndex(of: v), default: []].append(v.speedMps) } }
        func mean(_ lane: Int) -> Double { speeds[lane]!.reduce(0, +) / Double(speeds[lane]!.count) }
        #expect(mean(0) < mean(1))
        #expect(mean(1) < mean(2))
    }

    @Test func followersKeepTheTimeHeadwayAndNeverOverlap() throws {
        // One lane, wide jitter: fast cars catch slow ones and must queue at the headway gap.
        let t = try realTrafficTuning { $0.noLaneChanges(); $0.perVehicleSpeedJitterFraction = 0.3 }
        let f = t.following
        let road = StraightRoad(laneCount: 1, lengthMetres: 40_000)
        var h = try Harness(tuning: t, road: road, playerSpeed: 60, playerLane: 0)
        var settled = 0
        for _ in 0..<5400 {
            h.step()
            let cars = h.director.vehicles.sorted { h.distance(of: $0) < h.distance(of: $1) }
            for (follower, leader) in zip(cars, cars.dropFirst()) {
                let gap = h.distance(of: leader) - leader.size.x / 2 - (h.distance(of: follower) + follower.size.x / 2)
                #expect(gap > f.minGapMetres * 0.5, "bumpers closer than half the minimum gap: \(gap) m")
                let wanted = f.minGapMetres + follower.speedMps * f.timeHeadwaySeconds
                // Held back by the leader, not just cruising at its own speed.
                let own = h.director.cars.first { $0.state.id == follower.id }.map {
                    h.director.desiredSpeed(of: $0, testTick(road: road), config: h.director.config!) } ?? 0
                if abs(follower.speedMps - leader.speedMps) < 0.05, follower.speedMps < own - 0.5 {
                    settled += 1
                    #expect(abs(gap - wanted) < wanted * 0.1, "settled gap \(gap) vs headway gap \(wanted)")
                }
            }
        }
        #expect(settled > 50, "no car ever settled behind a slower leader, so the headway was not exercised")
    }

    @Test func trafficBrakesForTheStationaryPlayerAheadInItsLane() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        var h = try Harness(tuning: t, playerSpeed: 0, playerLane: 1)
        var nearest = Double.infinity
        for _ in 0..<3600 {
            h.step()
            for v in h.director.vehicles where h.laneIndex(of: v) == 1 && h.distance(of: v) < h.playerDistance {
                nearest = min(nearest, h.playerDistance - h.player.size.x / 2 - (h.distance(of: v) + v.size.x / 2))
            }
        }
        #expect(nearest.isFinite)
        #expect(nearest >= t.following.minGapMetres * 0.5, "a car reached \(nearest) m from the player's bumper")
    }

    // MARK: Lane changes (R-TRF-5)

    @Test func laneChangeTimingMatchesTheIndicatorAndDuration() throws {
        // One car on the road, change chance forced to 1 per tick: it indicates, waits, then moves over the duration.
        let t = try realTrafficTuning { $0.laneChange.chancePer10Seconds = 600; $0.densityVehiclesPerLaneKm["primary"] = 1 }
        let lc = t.laneChange
        var h = try Harness(tuning: t, playerSpeed: 30)
        var tIndicator: Double?, tMove: Double?, tDone: Double?
        var startX = 0.0, startLane = -1
        var subject: VehicleID?
        var elapsed = 0.0
        for _ in 0..<2400 {
            h.step(); elapsed += h.dt
            guard let v = h.director.vehicles.first(where: { subject == nil || $0.id == subject }) else { continue }
            if tIndicator == nil, v.indicator != .none {
                tIndicator = elapsed; startX = v.pose.position.x; startLane = h.laneIndex(of: v); subject = v.id
                #expect(v.indicator == .left || v.indicator == .right)
            }
            if tIndicator != nil, tMove == nil, abs(v.pose.position.x - startX) > 1e-6 { tMove = elapsed }
            if tMove != nil, tDone == nil, abs(abs(v.pose.position.x - startX) - h.road.laneWidth) < 1e-9 { tDone = elapsed; break }
        }
        let (a, b, c) = (try #require(tIndicator), try #require(tMove), try #require(tDone))
        #expect(abs((b - a) - lc.indicatorBeforeSeconds) < 3 * h.dt, "indicator lead \(b - a) s")
        #expect(abs((c - b) - lc.durationSeconds) < 3 * h.dt, "move time \(c - b) s")
        #expect(startLane >= 0)
    }

    @Test func indicatorSideMatchesTheDirectionOfTheMove() throws {
        let t = try realTrafficTuning { $0.laneChange.chancePer10Seconds = 600 }
        var h = try Harness(tuning: t, playerSpeed: 30)
        var checked = 0
        var last: [VehicleID: Double] = [:]
        for _ in 0..<2400 {
            h.step()
            for v in h.director.vehicles {
                if let before = last[v.id], v.indicator != .none, abs(v.pose.position.x - before) > 1e-6 {
                    // +X is east = right of travel (north): moving right means the right indicator.
                    #expect((v.pose.position.x > before) == (v.indicator == .right))
                    checked += 1
                }
                last[v.id] = v.pose.position.x
            }
        }
        #expect(checked > 20)
    }

    @Test func noLaneChangesWhenTheChanceIsZero() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        var h = try Harness(tuning: t, playerSpeed: 30)
        var lanes: [VehicleID: Int] = [:]
        for _ in 0..<3000 {
            h.step()
            for v in h.director.vehicles {
                #expect(v.indicator == .none)
                #expect(lanes.updateValue(h.laneIndex(of: v), forKey: v.id).map { $0 == h.laneIndex(of: v) } ?? true)
            }
        }
        #expect(lanes.count > 10)
    }

    @Test func laneChangesHappenAtTheConfiguredRate() throws {
        // chance 0.15 per 10 s per car: an indicator start roughly every 67 car-seconds when the gaps are clear.
        let t = try realTrafficTuning()
        var h = try Harness(tuning: t, playerSpeed: 30)
        var starts = 0, carSeconds = 0.0
        var indicating = Set<VehicleID>()
        for _ in 0..<7200 {
            h.step()
            carSeconds += Double(h.director.vehicles.count) * h.dt
            for v in h.director.vehicles {
                if v.indicator != .none { if indicating.insert(v.id).inserted { starts += 1 } } else { indicating.remove(v.id) }
            }
        }
        let rate = Double(starts) / carSeconds * 10
        #expect(starts > 5)
        #expect(rate > t.laneChange.chancePer10Seconds * 0.4 && rate < t.laneChange.chancePer10Seconds * 1.4, "rate \(rate)")
    }

    @Test func laneChangeGapRulesAheadAndBehind() throws {
        let t = try realTrafficTuning()
        let lc = t.laneChange
        let road = StraightRoad(lengthMetres: 20_000)
        var director = try TrafficDirector(tuning: t, mphToMps: mphToMps)
        let config = try #require(director.config)
        func car(id: UInt32, lane: Int, at distance: Double) -> TrafficCar {
            TrafficCar(state: VehicleState(id: VehicleID(id), kind: .traffic(type: "hatchback"),
                                           pose: Pose(position: Vec3(0, 0, -distance), yaw: 0), speedMps: 20, steerAngle: 0,
                                           lane: LaneRef(road: road.road, lane: lane), indicator: .none, lights: [], spinning: false,
                                           size: Vec3(4, 1.8, 1.5)), road: road.road, lane: lane, distance: distance, jitter: 0)
        }
        let me = car(id: 1, lane: 1, at: 1000)
        // Bumper gaps: other centre minus 4 m of two half-lengths.
        func clear(otherAt: Double) -> Bool {
            director.cars = [me, car(id: 2, lane: 2, at: otherAt)]
            return director.laneIsClear(for: me, lane: 2, config: config)
        }
        #expect(!clear(otherAt: 1000 + 4 + lc.minGapAheadMetres - 0.5))
        #expect(clear(otherAt: 1000 + 4 + lc.minGapAheadMetres + 0.5))
        #expect(!clear(otherAt: 1000 - 4 - lc.minGapBehindMetres + 0.5))
        #expect(clear(otherAt: 1000 - 4 - lc.minGapBehindMetres - 0.5))
        // A car already moving into that lane blocks it too.
        var mover = car(id: 3, lane: 0, at: 1000 + 4 + lc.minGapAheadMetres - 0.5)
        mover.phase = .changing(target: 2, progress: 0.3)
        director.cars = [me, mover]
        #expect(!director.laneIsClear(for: me, lane: 2, config: config))
        // A different lane is unaffected.
        director.cars = [me, car(id: 2, lane: 0, at: 1005)]
        #expect(director.laneIsClear(for: me, lane: 2, config: config))
    }

    @Test func neverMovesIntoThePlayerAlongside() throws {
        // Rule in isolation: widen the player radius so the gap rules alone would allow the move.
        let t = try realTrafficTuning { $0.laneChange.neverIntoPlayerWithinMetres = 40 }
        let road = StraightRoad(lengthMetres: 20_000)
        var director = try TrafficDirector(tuning: t, mphToMps: mphToMps)
        let config = try #require(director.config)
        let me = TrafficCar(state: VehicleState(id: VehicleID(1), kind: .traffic(type: "hatchback"),
                                                pose: Pose(position: Vec3(0, 0, -1000), yaw: 0), speedMps: 20, steerAngle: 0,
                                                lane: LaneRef(road: road.road, lane: 0), indicator: .none, lights: [], spinning: false,
                                                size: Vec3(4, 1.8, 1.5)), road: road.road, lane: 0, distance: 1000, jitter: 0)
        let behindBy = t.laneChange.minGapBehindMetres + 10
        func obstacle(isPlayer: Bool) -> TrafficObstacle {
            TrafficObstacle(road: road.road, roadSlot: 0, lane: 1, otherLane: nil, distance: 1000 - behindBy, length: 4, speed: 20, isPlayer: isPlayer)
        }
        director.obstacles = [obstacle(isPlayer: false)]
        #expect(director.laneIsClear(for: me, lane: 1, config: config), "police car with a clear gap does not block")
        director.obstacles = [obstacle(isPlayer: true)]
        #expect(!director.laneIsClear(for: me, lane: 1, config: config), "player within \(t.laneChange.neverIntoPlayerWithinMetres) m blocks")
    }

    @Test func trafficNeverChangesIntoTheLaneOfAPlayerAlongside() throws {
        let t = try realTrafficTuning { $0.laneChange.chancePer10Seconds = 600 }
        let limit = t.laneChange.neverIntoPlayerWithinMetres
        var h = try Harness(tuning: t, playerSpeed: 0, playerLane: 1)
        var lastLane: [VehicleID: Int] = [:]
        var changes = 0, alongsideTicks = 0
        for _ in 0..<3600 {
            h.step()
            for v in h.director.vehicles {
                let lane = h.laneIndex(of: v)
                let alongside = abs(h.distance(of: v) - h.playerDistance) < limit
                if alongside && lane != 1 { alongsideTicks += 1 }
                if let before = lastLane[v.id], before != lane {
                    changes += 1
                    #expect(!(lane == 1 && alongside), "\(v.id) cut into the player's lane alongside")
                }
                lastLane[v.id] = lane
            }
        }
        #expect(changes > 20)
        #expect(alongsideTicks > 100, "cars did pass alongside the player")
    }

    // MARK: Contact (R-TRF-6)

    @Test func hardContactSpinsThenRecovers() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        let spin = t.afterContact
        var h = try Harness(tuning: t, playerSpeed: 30)
        for _ in 0..<600 { h.step() }
        let victim = try #require(h.director.vehicles.first { $0.speedMps > 5 })
        h.director.applyContact(vehicle: victim.id, relativeSpeedMps: spin.trafficSpinsOnContactAboveMps + 0.1)
        #expect(h.director.vehicles.first { $0.id == victim.id }?.spinning == true)
        var stopped = false
        var elapsed = 0.0
        while elapsed < spin.trafficRecoverSeconds - 2 * h.dt {
            h.step(); elapsed += h.dt
            let v = try #require(h.director.vehicles.first { $0.id == victim.id })
            #expect(v.spinning, "still spinning at \(elapsed) s")
            stopped = stopped || v.speedMps < 0.5
        }
        #expect(stopped, "a spinning car comes to a stop")
        for _ in 0..<Int(4 * Double(TickRate.standard.hz)) { h.step() }
        let after = try #require(h.director.vehicles.first { $0.id == victim.id })
        #expect(!after.spinning)
        #expect(after.indicator == .none)
        #expect(after.speedMps > 5, "recovered and driving again")
    }

    @Test func gentleContactDoesNotSpinTheCar() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        var h = try Harness(tuning: t, playerSpeed: 30)
        for _ in 0..<600 { h.step() }
        let victim = try #require(h.director.vehicles.first)
        h.director.applyContact(vehicle: victim.id, relativeSpeedMps: t.afterContact.trafficSpinsOnContactAboveMps)
        #expect(h.director.vehicles.first { $0.id == victim.id }?.spinning == false)
        h.director.applyContact(vehicle: VehicleID(9999), relativeSpeedMps: 30)
        #expect(h.director.vehicles.allSatisfy { !$0.spinning })
    }

    @Test func followersStopBehindASpinningCar() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        let road = StraightRoad(laneCount: 1, lengthMetres: 40_000)
        var h = try Harness(tuning: t, road: road, playerSpeed: 60, playerLane: 0)
        for _ in 0..<1800 { h.step() }
        let lead = try #require(h.director.vehicles.min { abs(h.distance(of: $0) - h.playerDistance - 150) < abs(h.distance(of: $1) - h.playerDistance - 150) })
        h.director.applyContact(vehicle: lead.id, relativeSpeedMps: 20)
        var closest = Double.infinity
        for _ in 0..<Int(t.afterContact.trafficRecoverSeconds * 60 - 5) {
            h.step()
            guard let l = h.director.vehicles.first(where: { $0.id == lead.id }) else { break }
            for v in h.director.vehicles where h.distance(of: v) < h.distance(of: l) {
                closest = min(closest, h.distance(of: l) - l.size.x / 2 - (h.distance(of: v) + v.size.x / 2))
            }
        }
        #expect(closest > 0, "a follower drove into the spinning car (gap \(closest) m)")
    }
}
