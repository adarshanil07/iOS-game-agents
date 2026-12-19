# T-021 + T-033 security and compliance re-review
owner: security-compliance · 2026-12-19 · I flag legal risk; I am not a lawyer.

Inputs: `build/review/T-021-T-033.diff`, worktree `.claude/worktrees/agent-a753b10000c0905b9` (commit 1825670), `docs/reports/T-033-game-designer.md`, my earlier `docs/reports/T-020-T-021-security-compliance.md` (§2, §3). No real shop or brand names appear in this report.

## Verdict: changes-requested (1 must)

| Earlier item | Status |
|---|---|
| §2 T-021 must: "Charlie Brown's Roundabout" in full | **pass** |
| §2 should: `shopsNote` points to `secrets/shop-names.md` | pass |
| §3 D-P08 conditions 1-5 | **pass** (livery art still to be checked when drawn) |
| §3 condition 6: D-P08 wording in `docs/DECISIONS.md` | pass (already applied) |
| §3 option 1: van spot drawn per run | **fail in Time Trial**: see must 1 |

## 1. Name audit and rule 23

- `map-pipeline audit --banned secrets/banned-names.txt` on the worktree `data/`: 24 files, **0 hits**.
- On the three docs in the diff (`docs/GDD.md`, `docs/reports/T-021-game-designer.md`, `docs/reports/T-033-game-designer.md`): 1 hit, at `T-033-game-designer.md:38`. It is a **false positive**: a common English word that is also a fuel brand matched as a substring. No change needed. `GDD.md` and the T-021 report: 0 hits.
- Every added line in the diff that names the roundabout uses "Charlie Brown's Roundabout" in full: route `name`, `sections[r1s1].name`, `keyPoints[1]`, flyover notes, GDD §3b, §6.1, §9.1, §9.2, D-36. The only shortened form in the diff is the designer's quote of the r4 problem (report line 39), which is fine.
- All 5 edited JSON files parse (`python3 -m json.tool`).

Outside the diff (should, next designer task, not blocking T-033):
- `data/levels/r4_m11_southbound.json:23` finish `description` ("towards Charlie Brown's") and `:33` `shopsNote`: write the name in full.
- The same line 23 quotes the OSM name of junction node 328430, which is the shortened form. If the map pipeline ever keeps `motorway_junction` names for sign text, that name must be rewritten to the full name or dropped (rule 23). gameplay-engineer: add the case to the pipeline's name rewrite when r4 is built.
- New audit hits since my last report (not from this diff; add to the docs clean-up task): `docs/TASKS.md` (2), `docs/reports/T-020-code-reviewer.md` (1), `docs/reports/screens/T-028-hud.png` and `T-028-results.png` (binary noise, likely false positives).

## 2. Van candidates against D-P08 conditions 1-5

| Condition | r1s1_van1..4 | Result |
|---|---|---|
| 1. `type: mobileSpeed`, `source: design`, `illustrative: true`, no `osmNode`, never on a pole, gantry or fixed housing | All four records; `position` text says no pole, gantry or housing. van4's `sideRoadOsmWay` is a road, not an enforcement node: fine | pass |
| 2. Geometry only, method recorded | `mobileVanRules.method` records the method and says no police, TfL, council, partnership, FOI or commercial list was used; reasons cite only lanes, limits, slips and layers from OSM | pass |
| 3. Posted OSM limit | All 50 mph; van1's zone (780-930 m) starts after the 40 to 50 change at 759 m; the others are on stretches that are 50 mph throughout | pass |
| 4. Livery | GDD 4.6.1: fictional force or generic "SPEED CHECK" plus our own HUD icon; no partnership, council, Met or TfL name, logo or mark; no copy of a real van layout | pass at spec level. The art is still to be checked when art-audio draws it |
| 5. Copy | GDD 4.6.1 "Copy" bullet, About note covers vans, no store claim | pass |

Spacing (1320 / 1200 / 1512 m) and distance from the start are consistent. A fixed first-run spot (`r1s1_van1`) is allowed by option 1.

## 3. Time Trial uses `trafficSeed` for the van: not acceptable

Rule 8 says "Mobile vans are random per run". My option 1 meant the spot changes from run to run. With `runSeed = trafficSeed` in Time Trial, r1s1 Time Trial (the only mode in the slice) puts the van at one fixed spot in every run, for every player, for ever. That is my option 2 (fixed design position) without the rule amendment, and it makes the game more like a guide to "where the van is on the A406", which rule 8 and Apple 1.4.4 are there to prevent.

The designer's concern (comparable times) does not need a fixed spot:
- The van already uses its own generator (D-34), so a different van seed never changes traffic.
- All four spots are 50 mph zones of the same 150 m length, so slowing down costs about the same at each.
- The slice is unranked (§9.1 item 3).

**[must 1] Van seed in Time Trial must change per run.** Exact changes (game-designer, T-033 paths):
- `data/tuning/enforcement.json` `mobileVan`: add `"vanSeedSource": { "timeTrial": "perRun", "cleanLicence": "runSeed", "firstRun": "firstRunCandidateId" }` and extend `_seedNote`: "In Time Trial the van seed is a fresh random UInt64 drawn at run start (not trafficSeed), recorded in the run result and ghost so a replay is deterministic; the van generator is seeded with vanSeed XOR placementSeedSalt."
- `data/levels/r1_a406_westbound.json` `mobileVanRules.pickRule`: replace "(Time Trial run seed = this section's trafficSeed, so every Time Trial player faces the same van spot)" with "(Time Trial: seed = a fresh per-run van seed, never trafficSeed, so the spot changes from run to run while traffic stays the same)".
- `docs/GDD.md` §4.6.1 "Which spot": replace "Time Trial's run seed is the section's `trafficSeed`, so every Time Trial player on r1s1 meets the van at the same spot; Clean Licence runs have a random run seed, so the spot changes each run." with "In Time Trial the van has its own per-run seed (`vanSeedSource`), so the spot changes each run while traffic, seeded by `trafficSeed`, stays the same; in Clean Licence it comes from the run seed. The seed is saved with the run result and ghost."
- `docs/GDD.md` §4.11: "Van placement uses its own generator seeded with the run seed XOR ..." becomes "... seeded with the van seed (`enforcement.json: mobileVan.vanSeedSource`; in Time Trial a per-run seed, never `trafficSeed`) XOR ...".
- `docs/GDD.md` D-33 rationale: delete "Same spot for every Time Trial player keeps times comparable;" and write "the spot changes each run; traffic stays identical because vans use their own generator (D-34);".
- gameplay-engineer later: `GameCore` gets the van seed passed in (no global RNG), and a test shows two Time Trial runs with different van seeds have identical traffic.

If the producer and user would rather have a fixed Time Trial spot, the other route is option 2 (I amend rule 8 with the D-P08 exception). That needs the user's decision; it is not my default.

## 4. GDD §4.6.1 wording and livery

Approved apart from the "Which spot" sentence in must 1. Wording meets conditions 1-5 and the 4.6 camera-direction paragraph correctly says cam1/cam2 never warn, flash or ticket the player.

Should (not blocking):
- Livery art: art-audio must not trace or photo-match a real camera van (no real reference photo used as a texture or traced outline); the chequered force livery stays generic as already set for Capital Patrol in 4.7. I check the art before it is committed.
- van4 text: the level file says the van faces the main carriageway at 30 degrees from the service road; GDD says "rear camera looking back at approaching traffic". Make them agree (design consistency, not compliance).
- `blackCab` in `traffic.json`: the model must be our own generic London taxi shape, not a copy of a specific maker's current model (design right). Note for art-audio.
