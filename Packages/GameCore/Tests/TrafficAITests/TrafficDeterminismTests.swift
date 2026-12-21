// Owner: gameplay-engineer (T-024). R-TRF-7: same seed, same traffic; and the step-time budget.
import Foundation
import Testing
import CoreContracts
import CoreTestSupport
@testable import TrafficAI

@Suite struct TrafficDeterminismTests {
    static let ticks = 10_000

    /// A long road and a player driving at 30 m/s for the whole run.
    func makeHarness(seed: UInt64) throws -> Harness {
        try Harness(seed: seed, road: StraightRoad(lengthMetres: 20_000), playerDistance: 100, playerSpeed: 30)
    }

    func runDigest(seed: UInt64) throws -> (digest: UInt64, spawned: UInt32, count: Int) {
        var h = try makeHarness(seed: seed)
        for _ in 0..<Self.ticks { h.step() }
        return (Digest.of(h.director.vehicles), h.ids.next - 1, h.director.vehicles.count)
    }

    @Test func sameSeedGivesTheSameVehicleListAfter10000Ticks() throws {
        let a = try runDigest(seed: 1_406_001)
        let b = try runDigest(seed: 1_406_001)
        #expect(a.digest == b.digest)
        #expect(a.count > 10, "the run must contain traffic or the digest proves nothing")
        #expect(a.spawned > 50)
    }

    @Test func differentSeedsGiveDifferentTraffic() throws {
        let a = try runDigest(seed: 1)
        let b = try runDigest(seed: 2)
        #expect(a.digest != b.digest)
    }

    @Test func everyDrawComesFromThePassedGenerator() throws {
        // Two directors stepped in lockstep with their own generators match two sequential runs:
        // no hidden global random or time state is shared between instances.
        var x = try makeHarness(seed: 11), y = try makeHarness(seed: 12)
        var untouched = x.rng
        for _ in 0..<2000 { x.step(); y.step() }
        #expect(x.rng != untouched, "the passed generator was advanced")
        _ = untouched.next()
        var xAlone = try makeHarness(seed: 11), yAlone = try makeHarness(seed: 12)
        for _ in 0..<2000 { xAlone.step() }
        for _ in 0..<2000 { yAlone.step() }
        #expect(Digest.of(x.director.vehicles) == Digest.of(xAlone.director.vehicles))
        #expect(Digest.of(y.director.vehicles) == Digest.of(yAlone.director.vehicles))
        #expect(x.rng == xAlone.rng)
        #expect(!x.director.vehicles.isEmpty)
    }

    @Test func aDifferentGeneratorStateChangesTheTraffic() throws {
        // Same director, same road, generators from different streams of one seed: the traffic follows the generator.
        var a = try makeHarness(seed: 5)
        var b = try makeHarness(seed: 5)
        b.rng = SeededGenerator.stream(.trafficLaneChange, seed: 5)
        for _ in 0..<1500 { a.step(); b.step() }
        #expect(Digest.of(a.director.vehicles) != Digest.of(b.director.vehicles))
    }

    @Test func stepTimeWithFortyVehiclesIsUnderHalfAMillisecond() throws {
        // Five lanes so the 40-vehicle cap, not the headway room, is the limit.
        let t = try realTrafficTuning { $0.densityVehiclesPerLaneKm["primary"] = 200 }
        var h = try Harness(tuning: t, road: StraightRoad(laneCount: 5, lengthMetres: 40_000), playerDistance: 100, playerSpeed: 30)
        for _ in 0..<1800 { h.step() }
        #expect(h.director.vehicles.count == t.maxActiveVehicles, "benchmark needs the full 40 vehicles")

        // The 1800 steps above are the warm-up. The budget applies to the quietest of many short batches, so other
        // programs loading the machine do not decide the result. The world is built outside the timed region.
        let batchSize = 8       // short batches fit inside one scheduler slice
        let batchCount = 200    // many of them: the quietest one reflects the code, not the machine load
        var batchAverages: [Double] = []
        var worstMs = 0.0
        var peakVehicles = 0
        let clock = ContinuousClock()
        func milliseconds(_ d: Duration) -> Double { Double(d.components.seconds) * 1000 + Double(d.components.attoseconds) / 1e15 }
        for _ in 0..<batchCount {
            var total = Duration.zero
            for _ in 0..<batchSize {
                let previous = h.player
                h.player.pose.position.z -= h.player.speedMps * h.dt
                var world = testTick(road: h.road, player: h.player, tick: h.tick)
                world.previousPlayer = previous
                world.view = ViewCone(apex: h.player.pose.position, yaw: 0, halfAngleRadians: h.viewHalfAngle, rangeMetres: h.viewRange)
                h.tick += 1
                let elapsed = clock.measure { _ = h.director.step(world, police: [], ids: &h.ids, rng: &h.rng) }
                total += elapsed
                worstMs = max(worstMs, milliseconds(elapsed))
                peakVehicles = max(peakVehicles, h.director.vehicles.count)
            }
            batchAverages.append(milliseconds(total) / Double(batchSize))
        }
        let averageMs = batchAverages.min()!
        print("TRAFFIC BENCHMARK: \(peakVehicles) vehicles, step average \(String(format: "%.4f", averageMs)) ms (quietest of 200 batches of 8 steps; median \(String(format: "%.3f", batchAverages.sorted()[batchAverages.count / 2])) ms), worst single step \(String(format: "%.3f", worstMs)) ms")
        #expect(peakVehicles == t.maxActiveVehicles)
        #expect(averageMs < 0.5)
    }
}
