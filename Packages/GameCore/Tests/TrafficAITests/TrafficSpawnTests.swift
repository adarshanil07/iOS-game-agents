// Owner: gameplay-engineer (T-024). R-TRF-1, R-TRF-2, R-TRF-3 on a StraightRoad.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

@Suite struct TrafficSpawnTests {
    /// Vehicles inside the spawn/count window around the player.
    func inWindow(_ h: Harness, _ t: TrafficTuning) -> Int {
        let lo = h.playerDistance - t.spawnBehindMetres, hi = h.playerDistance + t.spawnAheadMaxMetres
        return h.director.vehicles.filter { (lo...hi).contains(h.distance(of: $0)) }.count
    }

    @Test func defaultDirectorWithoutTuningNeverSpawns() {
        var model = TrafficDirector()
        var rng = SeededGenerator.stream(.traffic, seed: 1)
        var ids = VehicleIDAllocator()
        for tick in 0..<120 { _ = model.step(testTick(tick: UInt64(tick)), police: [], ids: &ids, rng: &rng) }
        #expect(model.vehicles.isEmpty)
        #expect(ids.next == 1)
    }

    @Test func densityPerLaneKmFillsTheWindowToTheTarget() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        var h = try Harness(tuning: t)
        for _ in 0..<1200 { h.step() }
        let general = 3.0
        let target = Int(t.densityVehiclesPerLaneKm["primary"]! * general * (t.spawnBehindMetres + t.spawnAheadMaxMetres) / 1000)
        #expect(target > 10)
        #expect(inWindow(h, t) == target)
    }

    @Test func densityFollowsTheRoadClass() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        func count(_ roadClass: RoadClass) throws -> Int {
            let road = StraightRoad(lengthMetres: 20_000)
            var h = try Harness(tuning: t, tags: TrafficRoadTags(classByRoad: [road.road: roadClass]), road: road)
            for _ in 0..<1200 { h.step() }
            return inWindow(h, t)
        }
        let slip = try count(.slip), motorway = try count(.motorway), trunk = try count(.trunk)
        #expect(slip < motorway)
        #expect(motorway < trunk)
        // A class with no density entry gets no traffic (fail closed to empty road, not to a guess).
        #expect(try count(.residential) == 0)
    }

    @Test func neverMoreThanMaxActiveVehicles() throws {
        let t = try realTrafficTuning { $0.maxActiveVehicles = 12; $0.densityVehiclesPerLaneKm["primary"] = 1000 }
        var h = try Harness(tuning: t)
        var peak = 0
        for _ in 0..<2400 { h.step(); peak = max(peak, h.director.vehicles.count) }
        #expect(peak == 12)
    }

    @Test func spawnsOnlyOutsideTheViewCone() throws {
        // A wide, long cone covers everything ahead: only the point behind the player can spawn.
        var h = try Harness(viewRange: 1000, viewHalfAngle: 1.2)
        var spawned: [VehicleID: Double] = [:]
        for _ in 0..<1200 {
            let events = h.step()
            for case .vehicleSpawned(let id) in events {
                let v = try #require(h.director.vehicles.first { $0.id == id })
                spawned[id] = h.distance(of: v) - h.playerDistance
            }
        }
        #expect(spawned.count > 3)
        #expect(spawned.values.allSatisfy { $0 < 0 })

        // A cone that sees both ways spawns nothing at all.
        var blind = try Harness(viewRange: 1000, viewHalfAngle: .pi)
        for _ in 0..<600 { blind.step() }
        #expect(blind.director.vehicles.isEmpty)
    }

    @Test func spawnsOnlyInTheSpawnWindowAheadOrBehind() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        var h = try Harness(tuning: t)
        var offsets: [Double] = []
        for _ in 0..<2400 {
            let events = h.step()
            for case .vehicleSpawned(let id) in events {
                let v = try #require(h.director.vehicles.first { $0.id == id })
                offsets.append(h.distance(of: v) - h.playerDistance)
            }
        }
        #expect(offsets.count > 10)
        for offset in offsets {
            let ahead = (t.spawnAheadMinMetres...t.spawnAheadMaxMetres).contains(offset)
            let behind = abs(offset + t.spawnBehindMetres) < 1e-6
            #expect(ahead || behind, "spawned \(offset) m from the player")
        }
        #expect(offsets.contains { $0 > 0 } && offsets.contains { $0 < 0 })
    }

    @Test func despawnsBeyondTheDespawnDistanceBehind() throws {
        let t = try realTrafficTuning { $0.noLaneChanges() }
        // Player drives faster than every lane, so traffic falls behind and must be removed.
        var h = try Harness(tuning: t, playerSpeed: 40)
        var despawned = 0
        var worstBehind = 0.0
        for _ in 0..<2400 {
            for case .vehicleDespawned in h.step() { despawned += 1 }
            for v in h.director.vehicles { worstBehind = min(worstBehind, h.distance(of: v) - h.playerDistance) }
        }
        #expect(despawned > 5)
        #expect(worstBehind >= -t.despawnBehindMetres - 1.0)
        #expect(worstBehind < -t.spawnBehindMetres, "cars do fall behind before being removed")
    }

    @Test func spawnAndDespawnEventsMatchTheVehicleList() throws {
        var h = try Harness(playerSpeed: 30)
        var alive = Set<VehicleID>()
        for _ in 0..<2400 {
            for event in h.step() {
                switch event {
                case .vehicleSpawned(let id): #expect(alive.insert(id).inserted)
                case .vehicleDespawned(let id): #expect(alive.remove(id) != nil)
                default: break
                }
            }
            #expect(alive == Set(h.director.vehicles.map(\.id)))
        }
        #expect(h.ids.next > 5)
        #expect(h.director.vehicles.map(\.id) == h.director.vehicles.map(\.id).sorted())
    }

    @Test func busesSpawnOnlyOnBusRoutes() throws {
        let road = StraightRoad(lengthMetres: 20_000)
        let t = try realTrafficTuning { $0.mix = ["bus": 1, "hatchback": 1]; $0.noLaneChanges() }
        func types(busRoute: Bool, busOnly: Bool = true) throws -> Set<String> {
            var tuning = t
            tuning.busOnlyOnBusRoutes = busOnly
            var h = try Harness(tuning: tuning, tags: TrafficRoadTags(classByRoad: [road.road: .primary],
                                                                      busRoutes: busRoute ? [road.road] : []), road: road, playerSpeed: 30)
            var seen = Set<String>()
            for _ in 0..<3000 { h.step(); h.director.vehicles.forEach { seen.insert(trafficType($0)) } }
            return seen
        }
        #expect(try types(busRoute: false) == ["hatchback"])
        #expect(try types(busRoute: true) == ["bus", "hatchback"])
        #expect(try types(busRoute: false, busOnly: false).contains("bus"))
    }

    @Test func vehicleTypesFollowTheMix() throws {
        var h = try Harness(playerSpeed: 30)
        var counts: [String: Int] = [:]
        for _ in 0..<6000 {
            for case .vehicleSpawned(let id) in h.step() {
                let v = try #require(h.director.vehicles.first { $0.id == id })
                counts[trafficType(v), default: 0] += 1
            }
        }
        let mix = h.director.config!.tuning.mix
        #expect(counts.keys.allSatisfy { mix[$0] != nil })
        #expect(counts["bus"] == nil, "no bus route tagged")
        #expect(counts["hatchback", default: 0] > counts["lorry", default: 0])
        #expect(counts.values.reduce(0, +) > 50)
    }

    @Test func tuningLoadsFromTheDataFileAndFailsClosed() throws {
        let t = try realTrafficTuning()
        #expect(t.maxActiveVehicles == 40)
        #expect(t.laneSpeedFactorOfLimit.count == 4)
        // A missing key names the file and the key.
        let bad = DataSource.inMemory(["traffic.json": Data(#"{ "maxActiveVehicles": 40 }"#.utf8)])
        #expect(throws: DataError.self) { try TuningLoader(source: bad).load(TrafficTuning.self) }
        // Unusable values are rejected by the director instead of silently doing nothing.
        var empty = t; empty.mix = [:]
        #expect(throws: DataError.self) { try TrafficDirector(tuning: empty, mphToMps: mphToMps) }
        var noLanes = t; noLanes.laneSpeedFactorOfLimit = []
        #expect(throws: DataError.self) { try TrafficDirector(tuning: noLanes, mphToMps: mphToMps) }
        #expect(throws: DataError.self) { try TrafficDirector(tuning: t, mphToMps: 0) }
        var unknownType = t; unknownType.mix = ["unicycle": 1]
        #expect(throws: DataError.self) { try TrafficDirector(tuning: unknownType, mphToMps: mphToMps) }
    }
}
