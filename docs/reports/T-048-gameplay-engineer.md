# T-048 Route heights are continuous

## Measured (before)
Every linked road end of r1s1 was checked two ways: the 88 junction links (previous road end to next road start) and all road ends that share a plan point (172 ends, 0.05 m). Two steps, both bridge to bridge:
- rt02 end 6.2 m -> rt03 start 7.0 m (0.80 m, junction jn02, about 10% of the run).
- op4682808 end 7.0 m -> op206976600 start 5.55 m (1.45 m, the opposite carriageway at the same flyover).
All other joints were within 0.05 m.

## Cause
`RoadModel.computeHeights` limited the ramp grade (8%) one way at a time. A short way (rt02 is 77 m) from a ground node to a deck node can only climb to 6.2 m, but the next way (rt03) starts at that same node and was given the full 7 m. The shared node ended up with two heights.

## Fix
- Pipeline: the grade limit now runs over the whole network (all ways, shared nodes), so a node has one height. Test `sharedNodeHasOneHeight`.
- Shipped file: no OSM cache is stored and nothing was fetched, so a deterministic `HeightSmoother` (new `map-pipeline smooth-heights --section r1s1`) levels joints on the existing file: lowest magnitude wins, grade limit 8.5% (8% plus 1 cm rounding slack). It lowers only; tunnels and underpasses were not involved.
- Result: 2 numbers changed: rt03 centreline[0].y 7 -> 6.2 and op4682808 centreline[8].y 7 -> 5.55.

## Nothing else differs
Script comparison old vs new (every key and value, recursively): exactly 2 differences, both `roads[*].centreline[*].y`. Plan lengths (the game measures lengths in plan, not 3D) identical: 19148.4178 m before and after; route length 5289.78 unchanged. 3D length is not used anywhere in GameCore or the pipeline; it moved 19152.086 -> 19152.124 m (+0.04 m), so medal and limit times are unaffected. Tuning untouched.
Max segment grade 8.14% before and after (rounding on the existing file), under the 12% limit.
Structures: deck height (max y of the flyover, 7 m) and cover zones unchanged; only the last/first deck point at each joint came down 0.8 / 1.45 m on the ramp side, so clearance over the road below at mid-span is unchanged. Junction jn02 already sat at 6.2 m and now matches both roads. No sign, camera, signal, prop or marking lies within 30 m of the two changed points.

## Pins
No pinned digest or replay expectation changed. Existing tests passed unchanged. New tests: RoadGraphHeightContinuityTests (shipped file: links and coincident ends within 0.05 m, no slope over 12%), HeightContinuityTests (pipeline and smoother).
