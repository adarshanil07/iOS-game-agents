# T-101 Traffic on v2 roads (gameplay-engineer)

## Measured first (r1s1, 300 s, autopilot, seeds 1-3, van 9; temporary GameCoreTests probe, OBB overlap of every traffic pair)
Before: 101 / 80 / 42 car-car overlaps (seeds 2 / 3 / 1... first overlaps listed per pair). Stalls (< 0.3 m/s for 10 s): 0.
Causes, both in spawning:
1. `hasRoom` only looked at cars on the new car's own road, so two cars spawned either side of a road joint (end of road A, start of road B, same lane) appeared on top of each other. Fixed: `hasRoom` uses `shift(...)` (the same across-joint view driving uses), for traffic and for player/police.
2. A car spawned in a lane that ends, already inside its drop zone, had no room to move over and carried on into the neighbour lane at the joint. Fixed: `startsInDeadLane` rejects that spawn (draws are already made, so the RNG order is unchanged).
After: 0 overlaps and 0 stalls, seeds 1-6.

## Decisions / things I could not do
- No crossing traffic exists on r1s1: traffic lives on the route and opposing carriageways only (R-SIDE-3). The closest approach between cars on unconnected roads is 3.6 m (adjacent lanes) in 6 runs, and no car is ever on a `junction`/`sideRoad` road. So the roundabout has nothing to give way to and no exit to choose (cars follow the route/opposing chain through the ring); I did not build give-way logic that nothing could trigger. If side/ring traffic is wanted later it needs a GDD change.
- `junction(at:)` is on `RoadGraph`, not on `RoadQuerying`, and TrafficAI sees only CoreContracts. Using it would need an architect contract change (`func junction(at:) -> JunctionID?` with a nil default). Not needed for the above; request only if junction-aware rules are added.
- Lane data: merges already use `successors`/`pose` of the v2 mitred lanes (`continuation`, `laneEnds`, `escapeLane`, drop zone). New test proves the ending lane moves over before the road end at 8, 14 and 20 m/s.
- TrafficAITests cannot import RoadNetwork, so the r1s1 5-minute test is not committed. Snippet for GameCoreTests (producer/QA, T-119 area): /private/tmp copy of the probe was in the session; its core is below.
- Step budget test (40 vehicles, < 0.5 ms) still passes.

```swift
// Tests/GameCoreTests, imports: Foundation Testing CoreContracts CoreTestSupport RoadNetwork @testable GameCore
@Test(arguments: [1, 2, 3] as [UInt64]) func noTrafficOverlapsOrStallsOnR1S1(seed: UInt64) throws {
    let graph = try loadR1S1Graph()
    var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", seed: seed, vanSeed: 9), tuning: loadTuning(), road: graph)
    var ap = AutopilotPort(road: graph)
    var still: [VehicleID: Int] = [:]
    for _ in 0..<(60 * 300) {
        _ = sim.tick(ap.input(sim.state))
        let v = sim.state.vehicles.filter { if case .traffic = $0.kind { return true } else { return false } }
        for i in v.indices {
            for j in v.indices where j > i { #expect(!obbOverlap(v[i], v[j]), "\(v[i].id) \(v[j].id) tick \(sim.state.tick)") }
            still[v[i].id] = v[i].speedMps < 0.3 ? still[v[i].id, default: 0] + 1 : 0
            #expect(still[v[i].id]! < 600, "\(v[i].id) stalled")
        }
        if case .ended = sim.state.phase { break }
    }
}
// obbOverlap: separating-axis test on (pose.yaw forward/side axes, size.x length, size.y width), plan view.
```

## Fix round (traffic on v2)
- Root cause of the long ending-lane holds: spawns skipped in dead lanes changed which cars were near the player. Fix: such spawns are relocated to the continuing lane (`escapeLane`); `deadLaneFraction` = 0.5 (measured); `playerBeside` wait.
- Ending-lane hold (van 11, startLane 0), 13 seeds at deadLaneFraction 0.5: 1406001 1.00, 1406002 2.73, 1406003 1.25, 777 3.33, 4242 1.93, 90210 3.30, 31337 2.63, 555 1.78, 9822 1.05, 12288 0.27, 12973 2.22, 11329 1.27, 13795 0.00 s. At 1.0, 31337 held 5.32 s, so 0.5 was kept (0.75 and 0.25 not measured; no fitting to one seed).
- D-P21: bound is now 4.5 s. TrafficFairMergeTests updated; 11329 joins the strict list; the BUG-T119-1 known-issue test is gone.
- One known issue: outer-lane seed 777 scrapes v139 at 1.6 m/s (bound 1.5) at d 4430; hold time is fine. Other 6 outer-lane seeds strict.
- Full `swift test`: all pass except `stepTimeWithFortyVehiclesIsUnderHalfAMillisecond` once under full-suite parallel load (passes alone, 5/5 in its suite): a timing flake, not traffic logic.
- ZZDebugTests.swift deleted.
