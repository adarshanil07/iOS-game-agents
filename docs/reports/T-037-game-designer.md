# T-037 and T-038 (game-designer)
owner: game-designer · 2026-12-19

Worktree note: this worktree was stale (no data/routes/r1s1.route.json, no docs/reports/T-020c-gameplay-engineer.md, no T-037/T-038 in docs/TASKS.md). Those three were read from the main checkout. The edited files (level, modes.json, GDD) were checked against main first: their edited regions are the same in both copies.

## T-037 r1s1 metres in the WGS84 route frame

Source: road starts in docs/reports/T-020c-gameplay-engineer.md (fix round 2) and `routePath.lengthMetres` 5289.78 in data/routes/r1s1.route.json. Cross-check: the route file's van triggerDistance values match atM minus the road start (van1 930 - 760.7 = 169.3; van2 2250 - 2243.1 = 6.9; van3 3450 - 2492.3 = 957.7; van4 4962 - 4750.6 = 211.4).

Way boundaries: the route file's road starts, rounded to 0.1 m (as in the T-020c report). Points inside a way: mapped linearly between the old and new boundaries of that way (old haversine boundaries from the old lanesByStretch).

| Field | Old (haversine) | New (WGS84) |
|---|---|---|
| lengthMetres, estimatedLengthMetres | 5273 | 5289.78 |
| lanesByStretch boundaries | 230, 307, 598, 759, 1016, 1301, 1745, 3794, 4159, 4466, 4734, 5273 | 230.2, 307.6, 599.3, 760.7, 1018.3, 1304.6, 1750.4, 3806.9, 4173.3, 4481.3, 4750.6, 5289.78 |
| speedLimitChanges atM | 230, 759 | 230.2, 760.7 |
| r1s1_cam1 abeamRouteM | 1113 | 1115.7 |
| r1s1_cam2 abeamRouteM | 5073 | 5089.7 (finish 200.1 m past it) |
| exits atM | 1745, 3794, 4962 | 1750.4, 3806.9, 4978.7 |
| exitsAfterFinish atM | 5343 | 5359.8 |
| merges atM | 1016, 1301, 2748 (approx), 4734 | 1018.3, 1304.6, 2757 (approx), 4750.6 |
| finish offset on way 130751518 | 538 m | 539.2 m |
| estimatedLimitTimeSeconds | 242 (241.8) | 243 (242.6: 530.5 m at 40 mph + 4759.28 m at 50 mph) |

Van atM values and detection zones are **unchanged** (780-930, 2100-2250, 3300-3450, 4812-4962): atM is already measured from the start line on the route file, and the zone is atM - detectionRangeMetres (150). Each van's geometryReason was re-checked in the new frame and still meets every placement rule (van1 zone starts 19.3 m after the 40-to-50 change, 88.3 m before the merge; van2 499.6 m after the diverge, about 507 m before the merge; van3 356.9 m before the off-slip, 723.3 m before the underpass; van4 zone starts 61.4 m after the merge, 327.8 m before the finish).

Medals and save limits (modes.json), re-derived with 5289.78 m: gold 155.6, silver 182.4, bronze 220.4, cap 308.6, rounded to the nearest 5 s gives 155/180/220/310, the same as before. minPhysicalSeconds r1s1 = floor(5289.78 x 0.8 / 110) = 38, unchanged; r1 full route stays on its 9300 m estimate (67). Only the `_r1s1Derivation` and `_lengthsUsed` notes changed. Clean Licence limits: silver <= 303.3 s, gold <= 266.9 s (factors unchanged).

### Follow-ups for the producer
1. **r1s1_van4 vs its side-road mouth:** atM 4962 was set in the haversine frame. On the WGS84 route the service-road mouth (r1s1_exit3) is at about 4978.7 m, so van4 stands about 16.7 m before the mouth. Per the task, atM was not changed. It is visual only: detection uses atM. To put it back at the mouth, set van4 atM to 4979 (zone 4829-4979) and rebuild r1s1.route.json (one pipeline run; the route file changes). This would be a separate task. The candidate order is unchanged, so ranked draws stay the same.
2. MapPipeline test `r1s1 length 5273 +-20` (tools/MapPipeline/Tests BuildTests.swift:268) still passes (16.8 m over) but its reference value is now out of date. Change it to 5289.78 in a gameplay-engineer task if wanted.

## T-038 Clean Licence: van pass with blocked sight

Decision (GDD 4.6.1 "Legal pass vs unseen pass", D-42): line of sight decides only whether an offence is recorded. A pass is **legal** only if the player stayed at or under the offence threshold on every tick inside the detection zone. If the player was over the threshold on any zone tick but sight was blocked on every such tick, the pass is **unseen**. It gives no offence (the run continues), no `cameraPassedLegally`, no `cameraPassedLegallyPoints`, no legal-pass feel cue, no `spottedVanPoints` and no `spots` challenge count. Tutorial step 4 still completes ("Car passes the camera"). No tuning change was needed: the existing keys cover it.

Why: Clean Licence rewards obeying the limit. Paying a bonus for speeding behind a bus would make hiding behind tall vehicles a points strategy.

### Engineering impact (needs tasks)
- GameCore Enforcement (CameraEnforcer.swift `markPassed` / `resolve`): today a van pass with no ticket emits `cameraPassedLegally`, even when the player sped with blocked sight. The van pass must record "over threshold on any zone tick" and emit `cameraPassedLegally` only when that flag is false. Tests are listed in GDD 4.6.1.
- GameUI TutorialController completes step 4 on `cameraPassedLegally`, `cameraFlash` or `ticket`. An unseen pass emits none of these, so step 4 would stall. Either add a pass-resolved event (for example `cameraPassedUnseen(CameraID)`; Contracts change, so it goes to the architect) or complete step 4 when route distance passes the camera.
