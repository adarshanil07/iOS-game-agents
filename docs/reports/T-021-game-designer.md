# T-021 Map-data verification for r1s1 (game-designer)

Owner: game-designer · Date: 2026-12-19 · Status: done (D1 decided in D-P08 on 2026-12-19; follow-ups applied in T-033, see docs/reports/T-033-game-designer.md)

Sources: OpenStreetMap contributors (ODbL). Overpass through the maps.mail.ru mirror (overpass-api.de returned 502, overpass.kumi.systems had no database). Node lists for ways 130751518, 130751868 and 206978823 came from the OSM API 0.6. No real shop names appear in this report or in the data files. Shops are named by slot id and OSM id only.

## D1 (decided, D-P08): neither OSM fixed camera enforces the westbound route

**Decision (D-P08, user, option A of the producer's framing):** r1 stays westbound. cam1 and cam2 stay on the eastbound carriageway as AI-only flash cameras; player enforcement on r1s1 comes from a mobile camera van at a seeded design spot (T-033, `mobileVanCandidates`). The options below are kept as the record of what was considered.

Both slice cameras sit on the **eastbound** carriageway:

| Camera | OSM node | On way | Way tags | Way direction | Result |
|---|---|---|---|---|---|
| r1s1_cam1 | 256248047 | 1532189723 | A406 trunk, oneway, lanes 2, `destination:ref:lanes:forward` = M11 | (51.59631, 0.02722) to (51.59610, 0.02856), bearing 104° | enforces eastbound |
| r1s1_cam2 | 1430128087 | 130751868 | A406 Walthamstow Avenue, oneway, lanes 3 | (51.60885, -0.03023) to Crooked Billet node 209231 (51.60401, -0.02224), bearing 132° | enforces eastbound |

Neither node has a `direction` tag. A camera on a one-way carriageway can only enforce that carriageway. Cross-check: the westbound ways (130751516, 130751518) lie south-west of the eastbound ways, which fits UK left-hand running, so the way directions are as stated.

Search for other enforcement in the box 51.585..51.622, -0.090..0.046: 11 `highway=speed_camera` nodes and 1 `type=enforcement` relation (20594384, a 20 mph zone off route). None is on the A406 westbound in r1s1 or r1s2. Nodes 9815235100 and 9814403638 (30 mph, south of the A406) and 3946349730 are on other roads.

GDD §9.1 item 5 (cameras r1s1_cam1/cam2 in the slice) cannot be met as written, and SECURITY rule 8 forbids placing fixed cameras by design. Options:

- **A (my recommendation): run r1 eastbound** (Crooked Billet to Charlie Brown's Roundabout). Both real cameras then enforce the player, and the run finishes at the Charlie Brown's Roundabout flyovers, so the approval screenshot works as the finish and results backdrop. Cost: the route's identity changes, the r4 (M11 southbound, ends at J4) to r1 chaining needs a rethink, and this file and the GDD §6.1 and §9.1 text must be redone. This needs user approval because GDD changes need it.
- **B: keep westbound.** Model cam1 and cam2 on the opposite carriageway, flashing eastbound AI traffic only. The slice then has no camera the player can trigger, so GDD §9.1 item 5 has to drop or wait for v1 design cameras (red-light and box cameras at the Crooked Billet off-slip signals, nodes 11917110901 and 11917110902).
- **C: keep westbound and add a local OSM patch file** (SECURITY rule 4) for a real westbound camera, but only if one is proven with allowed evidence (Mapillary reference only). security-compliance must approve. Editing OSM upstream needs the user's go-ahead.

In the data, cam1 and cam2 are now `verified: true`, `carriageway: "eastbound"` and `enforcesPlayerRoute: false`; after D-P08 their notes say "AI-only flash camera".

## Verified fields (r1s1)

| Field | Was | Now | Evidence |
|---|---|---|---|
| start | 51.5955, 0.0400 (beside the M11 northbound viaduct, way 131069040) | 51.5898045, 0.0386606 | node 256243573 on westbound way 206978823, 230 m before the viaducts |
| finish | 51.6060, -0.0270 (about 47 m off the centreline) | 51.6064184, -0.0271089 | way 130751518, 538 m from node 28794453 = 200 m past the point abeam cam2, 70 m before off-slip 4261844 |
| length | 4400 m (estimate) | **5273 m** | Overpass `length()` of 18 whole ways + 230 m + 538 m (haversine). Ways listed in `routeWays` |
| limit time | 200 s | 242 s | 529 m at 40 mph + 4744 m at 50 mph |
| lanes | "2-3" | per stretch, 2 to 5 | `lanesByStretch` (OSM `lanes` on each way) |
| speed-limit changes | unknown | 50→40 at 230 m (node 1202258750), 40→50 at 759 m (ways 23652361 and 230307627) | `maxspeed` on each way, all 50 mph elsewhere |
| flyover layers | none | layer 0/1/2 table | `flyovers` in the level file |
| side roads | rule only | 3 exits, 4 merges, 1 exit after the finish | `exits`, `merges`, `exitsAfterFinish` |
| bounds | south 51.590 | south 51.587 | the start was outside the old bounds |

Exits from the westbound carriageway (all of them from Overpass `way(bn)` on the nodes of `routeWays`):
1. 1745 m: Waterworks Corner (A104) off-slip, way 4329741 at node 256249453, 2 lanes, 50 mph. It continues as way 33630845.
2. 3794 m: Crooked Billet off-slip, way 1321597070 at node 256252306, 1 lane, 50 mph.
3. 4962 m: service road, way 129660221 at node 1430127986, 20 mph, about 70 m, dead end.
4. After the finish at 5343 m: off-slip way 4261844 at node 256256468 (30 mph). Not reachable.

Merges (traffic sources only): M11 southbound link 15136247 at 1016 m · Charlie Brown's Roundabout on-slip 262949506 at 1301 m · Waterworks Corner on-slip 4329745 at about 2748 m · Crooked Billet on-slip 1178483416 at 4734 m. Not a road: footbridge steps 460945057 at about 1.6 km (scenery).

There is no westbound exit or entry at George Lane.

## Shop slots

All 15 positions and categories match an OSM element (ids are in the level file). Corrections made:
- r1s1_shop09: the category was wrong. OSM has a Turkish-style takeaway (`cuisine=turkish`), not a pizza takeaway. **The spin-off catalogue entry so_i_r1_02 in docs/reports/T-007-game-designer.md needs the same fix.** That file is outside this task's paths.
- r1s1_shop12: it is south of the westbound carriageway (72 m), not north. Coordinates are refined.
- r1s1_shop15: longitude moved from -0.0210 to -0.0217 to the footprint centre.
- r1s1_shop01: latitude moved from 51.5920 to 51.5921. r1s1_shop02 is no longer "behind the start" because the start moved south.
- r1s1_shop13, 14 and 15 are beyond the eastbound carriageway: they can be seen but not reached from the westbound route.

Visibility (design decision, recorded as `shopVisibilityRule`). A shop is **keep** (full detail) if it is within 200 m of the westbound carriageway or reachable within 200 m along a drivable side road. Otherwise it is **backgroundOnly** (low detail, sign not readable).
- keep: 01 (205 m, landmark seen from the viaducts), 05, 06, 10, 11, 12, 13, 14
- backgroundOnly: 02, 03, 04, 07, 08, 09, 15

Candidates near the route that have no slot: convenience node 1091540389 (about 100 m from the westbound carriageway near the M11 link merge) and convenience way 685459484 (near Crooked Billet, eastbound side). They are optional for art-audio and are not added.

## OSM gaps that need a design placement

1. **D1, the camera direction** (above). This is the blocker.
2. **Deck heights and clearances** for the Charlie Brown's Roundabout stack: OSM gives layers 0/1/2 only. The map pipeline needs a design height per layer (I propose deck tops at 6.5 m for layer 1 and 13 m for layer 2) and ramp lengths. The Crooked Billet underpass (layers -1/-2/-1) needs a depth too. These go in the world/pipeline data, not in my files.
3. **Lane gain at the Waterworks Corner on-slip** (about 2748 m): way 4682655 stays `lanes=3`, so the merge taper and its length are a design placement (I propose a 1-lane taper of 150 m).
4. **Weaving stretch from 1301 to 1745 m** (5 lanes): OSM has no `turn:lanes` or `destination:lanes` on 48762075/4682656. Which lanes drop at Waterworks Corner (I propose the 2 left lanes) and the road markings are design.
5. **Service road 129660221**: no `oneway` and no `lanes` tag, and its end node 1587291273 has no other road. Design: 1 lane, two-way, blocked at the dead end.
6. **Waterworks Corner grade**: the westbound ways have no `layer`, and footbridge steps 460945057 cross nearby. The pipeline should treat the carriageway as at grade under a footbridge unless T-020 finds otherwise.
7. **Road markings, signs and gantries**: not in OSM for this stretch. The pipeline defaults apply (GDD §9.1 item 1).
8. **v1 design cameras** (rl1, rl2, bx1): not checked in depth because they are v1. Candidate stop-line signals for rl2 are nodes 11917110901 and 11917110902 (51.60065, -0.0103). For rl1, signals 9747519083 and 9747519090 are near Waterworks Corner, but they are not yet tied to the westbound off-slip. They stay `verified: false`.

## Other changes

- `data/tuning/modes.json`: `medals.timeTrial.r1s1` is now gold 155 / silver 180 / bronze 220 / timeCap 310, from 5273 m (`medals._r1s1Derivation`). The Clean Licence thresholds follow from limitTime 242 s: silver at most 302 s, gold at most 266 s.
- `data/tuning/hud.json`: added `statusColoursByColourBlindMode` with `okColour` and `warningColour` for each `colourBlindModes` entry. Tritanopia uses ok `#00858C` (teal) and warning `#FF5A36` (vermilion). The other modes use the existing blue/orange values. The keys mirror `colourBlindModes`, so GameUI can look up the current mode directly.
- `r1s2.start` now matches the new r1s1 finish (still `verified: false`). The top-level route estimate is now 9300 m.

## Follow-ups for others (outside my paths)

- **producer/user:** decide D1. Done: D-P08.
- **game-designer (next task):** update GDD §6.1 (r1s1 is about 5.3 km, not about 4.4 km) and §9.1 item 5; fix the shortened "Charlie Brown's Roundabout" in the route name, r1s1 section name and keyPoints[1] (SECURITY rule 23). Done in T-033.
- **game-designer:** fix the so_i_r1_02 category in `data/levels/routes.json` (done in T-033) and in the T-007 catalogue (outside T-033's paths; reported to the producer).
- **gameplay-engineer / T-020:** read `routeWays`, `lanesByStretch`, `exits` and `merges`. Anything keyed to r1s1 distance (tutorial triggers, camera warning distances) must use 5273 m and the new camera positions (abeam at 1113 m and 5073 m).
- **platform-ui-engineer:** replace the hard-coded teal and vermilion with `hud.json: statusColoursByColourBlindMode`.
