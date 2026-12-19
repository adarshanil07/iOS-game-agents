// Owner: gameplay-engineer (T-024b). Traffic on the opposing carriageway (GDD 4.3, 9.1 item 4).
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

@Suite struct TrafficOpposingTests {
    @Test func oncomingTrafficSpawnsAheadOnTheOpposingRoadAndDrivesTowardsThePlayer() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        var h = try DualHarness(tuning: t, playerSpeed: 20)
        var seen: [VehicleID: (z0: Double, lastZ: Double)] = [:]
        var spawnedAhead = 0
        for _ in 0..<3600 {
            for case .vehicleSpawned(let id) in h.step() {
                guard let v = h.director.vehicles.first(where: { $0.id == id }), h.isOncoming(v) else { continue }
                // Level with the player is z = -playerDistance; ahead means more negative z.
                let ahead = -v.pose.position.z - h.playerDistance
                #expect(ahead >= t.spawnAheadMinMetres - 5 || ahead <= -t.spawnBehindMetres + 5, "spawned \(ahead) m ahead")
                if ahead > 0 { spawnedAhead += 1 }
                #expect(abs(v.pose.yaw - .pi) < 1e-9, "oncoming cars face south")
            }
            for v in h.director.vehicles where h.isOncoming(v) {
                let prev = seen[v.id]
                if let prev { #expect(v.pose.position.z >= prev.lastZ - 1e-9, "oncoming cars never reverse") }
                seen[v.id] = (prev?.z0 ?? v.pose.position.z, v.pose.position.z)
            }
        }
        #expect(spawnedAhead > 5, "oncoming traffic must appear in front of the player")
        #expect(seen.values.contains { $0.lastZ - $0.z0 > 150 }, "cars travel the whole approach")
    }

    @Test func oncomingCarsDespawnOnceTheyAreBehindThePlayer() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        var h = try DualHarness(tuning: t, playerSpeed: 15)
        var despawned = 0
        for _ in 0..<5400 {
            for e in h.step() { if case .vehicleDespawned = e { despawned += 1 } }
            for v in h.director.vehicles where h.isOncoming(v) {
                let behind = (v.pose.position.z) - (-h.playerDistance)
                #expect(behind <= t.despawnBehindMetres + 5, "oncoming car \(behind) m behind the player")
            }
        }
        #expect(despawned > 5)
    }

    @Test func oncomingTrafficFollowsTheLimitAndNeverOverlaps() throws {
        let t = try realTrafficTuning { $0.noLaneChanges(); $0.perVehicleSpeedJitterFraction = 0.3 }
        var h = try DualHarness(tuning: t, road: DualRoad(laneCount: 2, oncomingLaneCount: 1), playerSpeed: 10)
        var checked = 0
        for _ in 0..<5400 {
            h.step()
            let cars = h.director.vehicles.filter { h.isOncoming($0) }.sorted { h.distance(of: $0) < h.distance(of: $1) }
            for (follower, leader) in zip(cars, cars.dropFirst()) {
                let gap = h.distance(of: leader) - leader.size.x / 2 - (h.distance(of: follower) + follower.size.x / 2)
                #expect(gap > t.following.minGapMetres * 0.5, "oncoming bumpers \(gap) m apart")
                checked += 1
            }
            for v in cars { #expect(v.speedMps <= Double(h.road.limitMph) * mphToMps * 1.5) }
        }
        #expect(checked > 50)
    }

    @Test func noOncomingTrafficWithoutAnOpposingCarriageway() throws {
        var h = try DualHarness(opposing: false, playerSpeed: 20)
        for _ in 0..<3000 { h.step() }
        #expect(!h.director.vehicles.isEmpty)
        #expect(h.director.vehicles.allSatisfy { !h.isOncoming($0) })
    }

    @Test func oncomingTrafficIsNotSpawnedWhereThePlayerIsFarFromTheOpposingRoad() throws {
        // A player 60 m off the road pair: the opposing road is not "beside" the player, so it gets no cars.
        var h = try DualHarness(playerSpeed: 0)
        h.player.pose.position.x = 80
        for _ in 0..<600 { h.step() }
        #expect(h.director.vehicles.allSatisfy { !h.isOncoming($0) })
    }

    @Test func maxActiveVehiclesCapCoversBothCarriageways() throws {
        let t = try realTrafficTuning { $0.densityVehiclesPerLaneKm["primary"] = 200 }
        var h = try DualHarness(tuning: t, road: DualRoad(laneCount: 4, oncomingLaneCount: 4), playerDistance: 100, playerSpeed: 20)
        var peak = 0, oncomingPeak = 0
        for _ in 0..<3000 {
            h.step()
            peak = max(peak, h.director.vehicles.count)
            oncomingPeak = max(oncomingPeak, h.director.vehicles.filter { h.isOncoming($0) }.count)
        }
        #expect(peak <= t.maxActiveVehicles)
        #expect(oncomingPeak > 0)
    }

    @Test func sameSeedGivesTheSameTrafficOnBothCarriageways() throws {
        func run(_ seed: UInt64) throws -> (UInt64, Int) {
            var h = try DualHarness(seed: seed, playerSpeed: 25)
            for _ in 0..<6000 { h.step() }
            return (Digest.of(h.director.vehicles), h.director.vehicles.filter { h.isOncoming($0) }.count)
        }
        let a = try run(3), b = try run(3), c = try run(4)
        #expect(a.0 == b.0)
        #expect(a.1 > 0)
        #expect(a.0 != c.0)
    }
}
