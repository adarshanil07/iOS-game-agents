# T-098 RoadNetwork v2 (gameplay-engineer)

## What changed
- **Mitred lane lines** (`RoadOffset.swift`, `RoadGraph+Locate.swift` `pose(on:)`): each centre-line vertex has one mitre vector shared by the two segments meeting there; the offset lane line blends the vectors along the segment. Continuous by construction (cap 3x for hairpins). Before: 2.0 m max step on a 0.25 m sampling (sd4682944_563955_b), 0.7 m at rt06 d=256.6. After: 0.34 m (0.25 m of travel plus the mitre stretch at a road start).
- **v2 data in the graph**: road edge profiles, junction polygons with islands, `BarrierData`, structure walls, road-edge barriers (offset along the mitre) and raised-island outlines (`BarrierKind.island`, height = junction kerb height). Origin shifting covers the new data. Files: `RoadGraphBuilder+V2.swift`, `RoadGraph+Surface.swift`, storage additions.
- **`surface(at:)`**: junction polygon first (island hole: raised = kerb at +kerb height, painted = line), then roads: lanes (asphalt, `line` within 5 cm of dividers/edge lines), then bands outward (hard shoulder, kerb at its band height, verge/footway, gravel); nil past the last band, past a road end, on another level (|dy| > 3 m), and for roads without edges beyond the lanes. When roads overlap, lanes beat shoulder beat kerb beat verge. Road grid boxes now include the edge bands.
- **`barrier(near:maxDistance:)`**: nearest barrier segment on the point's level; normal faces the query point; island normal is out of the island when the point is on the line.
- **`junction(at:)`** (new public helper): junction id whose polygon holds the point. Lane links through junctions are unchanged (`successors`).
- **TrafficAI**: `placementMetres = 10` is the one constant (old code used 1e4 = 100 m while the comment said "a metre"); comment now agrees. 2-5 m sideways moves are capped. `SidewaysCapProbe` (task-local, test-only, never read by the sim) counts ticks where the cap changed a pose.

## Decisions
- Deck parapets (`StructureData.Deck.parapet`) are not emitted as barriers: the deck has no height and the roads on it already carry `EdgeSide.barrier` (26 parapets in r1s1).
- Painted lines: 0.1 m wide, dividers between lanes and the edge line where the profile says `edgeLine`.
- 10 m placement threshold (not 1 m): a 1 m threshold would let a 2-5 m corner jump through.

## Acceptance
- v2 reading and queries: `RoadSurfaceTests` (synthetic, exact), `RoadSurfaceR1S1Tests` (lane centres, junction polygons, barrier data, walls).
- Max lane step: `RoadMitreTests` (r1s1 every non-scenery lane at 0.25 m sampling < 0.5 m; a synthetic 12 degree kink < 0.2 m). Both fail with the old per-segment offset (verified).
- Cap never fires: `TrafficSidewaysLimitTests.theCapNeverFiresOnAStraightRoadInFiveMinutes` runs here. **The r1s1 5-minute version could not be committed**: `TrafficAITests` and `RoadNetworkTests` cannot import each other (Package.swift), and `GameCoreTests` is outside my paths. I ran it as a temporary GameCoreTests test (autopilot, 300 s, seeds 1-3, van seed 9): probe count 0, 0, 0. With the old pose code seed 2 counted 2. Needs the producer or QA to add it to `Tests/GameCoreTests` (snippet below).
- Threshold/comment agree, 2-5 m move test: `TrafficSidewaysLimitTests`.
- **DrivingKerbTests through-street count: not touched** (settled by D-P19, per the brief).

```swift
// Tests/GameCoreTests, imports: Foundation Testing CoreContracts CoreTestSupport RoadNetwork TrafficAI @testable GameCore
@Test(arguments: [1, 2, 3] as [UInt64]) func sidewaysCapNeverFiresOnR1S1(seed: UInt64) throws {
    let graph = try loadR1S1Graph(); let tuning = try loadTuning()
    let probe = SidewaysCapProbe()
    try SidewaysCapProbe.$current.withValue(probe) {
        var sim = try Simulation(setup: driveSetup(mode: .timeTrial, section: "r1s1", seed: seed, vanSeed: 9), tuning: tuning, road: graph)
        var ap = AutopilotPort(road: graph)
        for _ in 0..<(60 * 300) { _ = sim.tick(ap.input(sim.state)); if case .ended = sim.state.phase { break } }
    }
    #expect(probe.count == 0)
}
```
