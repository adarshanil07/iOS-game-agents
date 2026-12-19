# T-051 Side-road bridges clear the carriageway

## Measured (before, every road pair of r1s1, centre lines crossing in plan, gap 0.3 to 5 m)
Exactly 4 crossings, all by two side roads (junction, player and opposing roads have none among themselves):
- sd23124794_450555149_b (Hale End Road) over rt14 1.30 m (x -2801, z -1138), over op130751517 2.06 m (x -2800, z -1151).
- sd556736878_34966128_f (B160) over rt14 1.51 m (x -3032, z -1182), over op130751517 0.65 m (x -3023, z -1193).
Raising the deck to full clearance is not possible: the approaches are 46 m and 22 m, so 8% ramps reach 3.7 m and 1.8 m at most.

## Fix
- `BridgeClearance` (pipeline, last build step) and `map-pipeline fix-bridges --section r1s1` (same code on the shipped file, no map fetch). A side road crossing in the band is cut 0.5 m before the first point within the crossed road's half width + 1 m, kept at least 2 m, flattened to its start height, its drivable length set to its length, its limit spans trimmed, and its own block prop moved to the new end.
- Result: sd23124794 is a 35.5 m stub (was 123 m, drivable 116.98) closed by block.bollards at (-2798.26, -1158.08). sd556736878 is a 2 m stub (was 184 m, drivable 178.12) closed by block.roadClosedBarrier at (-3021.8, -1199.58): the A406 edge is only 2.5 m from the roundabout mouth, so no more road fits.
- Junction links untouched: both stubs still have their one link from the roundabout ring; no link points to a missing road. No traffic or signal refers to either road (trafficOnSideRoads is false; checked by id search).
- HeightSmoother: `smooth`/`steps` now throw `PipelineError.build` for duplicate road ids and non-finite centreline values (new `validate`).

## Script comparison old vs new (every key, recursively)
Only: roads sd23124794 (centreline 11 -> 6 points, drivableLengthMetres 116.98 -> 35.5, speedLimits[0].toMetres 122.98 -> 35.5), roads sd556736878 (centreline 18 -> 3 points, drivable 178.12 -> 2, limit span end -> 2), and the two block props moved (pos and yaw). Route path, medal length 5289.78, cameras, vans, signals, junctions, buildings, cover zones, all other roads: identical.

## Pins
No pinned digest or replay expectation changed; all existing tests passed unchanged. Side-road test (drivable >= 30 or == length) already allows these stubs because drivable == length. New tests: BridgeClearanceTests (pipeline), RoadGraphHeightContinuityTests.noRoadSurfaceCrossesAnotherInTheDriveThroughBand (GameCore, shipped file).

## Fix round 1 (solid prop on a junction road)
- Found: block.roadClosedBarrier (-3021.8, -1199.58), 4.65 m wide, overlapped junction roads jr1305560995 (0.43 m) and jr1305561000 (0.33 m): the 2 m stub of sd556736878_34966128_f starts on the A406 roundabout ring, so no barrier fits clear.
- Fix: BridgeClearance.apply now backs a cut end off in 0.25 m steps until the block footprint (rotated, sampled) is clear of every route, opposing and junction road surface (centre line distance < half summed lane widths); if the 2 m minimum still overlaps, the road is dropped with its block, its junction links, and any junction left with no links. The same code ran on the pre-T-051 file (`map-pipeline fix-bridges`), no map fetch.
- Fails closed (PipelineError.build): crossing left after cutting; road without block kind; no block near the old end; kept stub reaching a crossed carriageway; dropped road still named elsewhere (e.g. a camera).
- Script diff of old (c825aad) vs new file, every key: ONLY removed road sd556736878_34966128_f, removed junction j34966128 (its only link was to that road), removed the one barrier prop. Nothing else differs (the other cut road, sd23124794, is identical: its bollards already cleared the opposing road; an earlier suspicion of 0.16 m was a bug in my own check script). No traffic, signal, sign or camera named the dropped road (checked by id search and by the throw).
- Pins: no pinned digest or replay changed. Test `cutRoadsAreClosed` was edited on purpose: it now expects the dropped road, junction and block to be gone (the old expectation described the 2 m stub).
- New tests: GameCore noSolidPropOverlapsARouteOpposingOrJunctionRoadSurface and pipeline noSolidPropOnACarriageway (both verified to fail on c825aad's file), plus pipeline tests for each new error and for the drop.
