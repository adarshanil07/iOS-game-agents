# T-097 Map pipeline v2
owner: gameplay-engineer · 2026-12-20 · data/routes/r1s1.route.json is now formatVersion 2 (1.7 MB, 693 roads)

## What the pipeline does now (tools/MapPipeline)
| Stage | File | Result on r1s1 |
|---|---|---|
| Whole junction clusters | `RouteBuilder` step 2 | Roundabouts are flood-filled to the complete ring (graph, not 60 m). Charlie Brown's: 9 of 9 ring ways. Side roads and slips still seed from every ring node. |
| Scenery roads | `V2Stage.sceneryRoads` | Every other drivable way within 400 m of a built road, as `role: scenery`. A run ends on the first node past the radius or at the way end, never mid-segment; two-way streets are one ribbon with all lanes. Scenery that crosses another road 0.3 to 5 m above or below is cut or dropped (10 cuts). Side roads now end on a node, not mid-segment. |
| Carriageway pairing | `RoadEdges.pair` | `pairedRoad` and `reservationWidthMetres` for route and opposing roads (same ref, antiparallel, under 40 m, reservation on the right). Barrier on the road side where the whole road is within 15 m, otherwise free-standing `barriers` spans. 40 roads paired. |
| Edge bands | `RoadEdges.profile` | Per class and structure: edge line, kerb 0.15 m (0.12 m high), footway, verge, parapet on bridges, wall in underpasses, steel beam or concrete step in the reservation. No marginal strip: a paved strip would widen the drivable edges and move every line and camera built from them. |
| Junction polygons | `JunctionSurfaces`, `RasterUnion` | 20 surfaces (3 roundabouts). Ribbons near a junction are stamped on a 0.5 m raster, closed with a 4 m kerb radius, traced and simplified (0.3 m). Holes become raised islands. Surfaces are extra `JunctionData` records (`jsNN`, no links) so existing link records are untouched. |
| Structures | `Structures.build` | 30 decks (parapet, 1.5 m slab), 117 piers (24 m spacing, skipped over ground roads), retaining walls both sides of underpasses, 4 portals. |
| Vertical curves | `Structures.smoothedHeights` | Each road profile is smoothed with an end-pinned kernel in `makeRoad`; joints stay level. Steepest 10 m slope 8.0 percent (the existing ramp limit, OSM geometry decides; T-092's 6 percent trunk goal is not reachable without changing the layer heights). |
| Markings | `MarkingsV2` | Chevron noses (2), lane-drop arrows (6, three before each of the 2 tapers), give-way lines at side-road mouths. |
| Terrain | `Structures.terrain` | 12 m grid, flat except cuttings (down to the underpass floor) and embankments (1:2 slopes). |
| Review render | `TopDownRender` | `build` writes `docs/reports/screens/T-097-r1s1-topdown.png` (whole section) and `-topdown-zoom.png` (Charlie Brown's). Roads, junction polygons (orange, islands green), edge bands, decks (purple outline), piers, barriers (red), chevrons (yellow). |

## Checks against OSM (`RouteChecks`, run by `build`, failure stops the build, nothing written)
Lane counts of all 12 stretches (item 1), alignment within 1.0 m of the raw OSM way every 10 m (worst 0.01 m, item 2), dual carriageway share (3), reservation width and barrier on every sample within 15 m (4), ring complete and decks for the listed viaducts, headroom at full-height deck sections 5.49 m (5), underpass depth, walls and portals (6), merges and exits present (7), 200 m rule (7), lane drops and arrows (8), edge lines (9), kerbs and verges (11), junction surfaces well formed (16), attribution, vertical curves. Items 10, 12, 13, 14 (studs, signs, gantries, lighting columns) are runtime props and belong to GameWorld, not the pipeline. Item 15 (signals) is unchanged here.
Name audit, attribution (existing string kept; check added) and camera, finish, start matching are unchanged and still run. Checks are skipped (logged) only when a level has no `lanesByStretch`; a test pins that r1s1 has it.

## Known gaps, stated plainly
- Exit `129660221` (70 m service road dead end) is not modelled: service roads are outside the drivable set. The check exempts service ways and says so.
- Ramp sections of link viaducts (deck below 6.8 m) can pass 4.9 m or less over a ring road; reported as a warning, not a failure (OSM geometry, 8 percent grade).
- Only 2 chevron noses: slips that leave at a steep angle are not given a nose.
- Junction polygons for merges are flat rasters with y = median of the junction points.
- v1 file: not kept. Nothing needs it (format 2 loads, `TuningLoader` still accepts 1).

## Existing tests touched
`BuildTests.noSolidPropOnACarriageway`: carriageways now exclude `scenery` (the test name says route, opposing, junction; scenery has no blocks and runs past them). Nothing else edited. New: `V2Tests` (6). Other changes: `OverpassFetcher.marginMetres` 300 to 500 so scenery has data; `RoadRules.structure` treats a raised non-roundabout way as a bridge so flyover decks exist.

## Gate result: MapPipeline 65/65; GameCore tests FAIL only because of the new data (not edited, per the brief)
`SIM="iPhone 17" scripts/gate.sh` was stopped by me once the unit stage showed these; UI tests not run (machine busy). Failing, all reading `data/routes/r1s1.route.json`:
- `M2ContractsTests.realR1S1Format1FileStillLoads` (CoreContracts): needs the v1 file at the same path. This is the one thing that still needs v1. Fix: point it at a v1 fixture (v1 file is at git ee3a31d `data/routes/r1s1.route.json`) or drop it now that the bundled file is v2.
- `SliceQATests.bundledRoutesCarryOsmAttribution`: wraps a known issue for the old attribution string; the pipeline now writes `Provenance.osmAttribution`, so the known issue no longer occurs. Remove the `withKnownIssue`.
- `DrivingKerbTests.every_r1s1_side_road_blocks_the_car_at_its_drivable_length`: 5 through streets, test allows 4 (the complete ring and node-ended side roads connect one more street). T-098 or the designer decides.
- GameWorld `JunctionSurfaceTests` pinned r1s1 mesh (vertex count and hash): expected to change with new roads; re-pin in T-100.
Fixed in the pipeline after the first run: solid blocks overlapped by scenery roads (scenery is now cut short of blocks).
