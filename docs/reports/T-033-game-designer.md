# T-033 Camera van design, traffic sizes, r1s1 text fixes (game-designer)

Owner: game-designer · Date: 2026-12-19 · Status: needs-review (security-compliance must approve the van wording; commit not made, see "Not done")

## What changed

| File | Change |
|---|---|
| `data/levels/r1_a406_westbound.json` | Route name, r1s1 section name and keyPoints[1] now say "Charlie Brown's Roundabout" in full. New `mobileVanCandidates` (4 spots) and `mobileVanRules` (pick rule, first-run spot, method, position, limit rule). cam1/cam2 notes: "AI-only flash camera (D-P08)". exits[2] `lanes: 1` + `lanesNote`, `oneway: false` + `onewayNote`. r1s1_shop01 `landmarkException: true` with a note; `shopVisibilityRule` names the exception. Both `shopsNote` entries point to `secrets/shop-names.md (local only)`. |
| `data/levels/routes.json` | `so_i_r1_02` category: Turkish-style takeaway. |
| `data/tuning/traffic.json` | `sizesMetres` for all 9 mix types (no note keys inside, so `[String: [Double]]` decodes); `following.accelMps2` 2.0; `laneChange.laneOwnershipThreshold` 0.5. |
| `data/tuning/enforcement.json` | `mobileVan`: `timeTrialSections ["r1s1"]`, `timeTrialVansPerSection 1`, `placementSeedSalt`, line-of-sight heights, `maxTicketsPerPass 1`, `warnsLikeFixedCamera`, verge offset, `vehicleType deliveryVan`, `collidable`. `cameraSources._mobileVanRule`. |
| `data/tuning/hud.json` | `palette._note`: `statusColoursByColourBlindMode` is canonical; `palette.good`/`warning` are legacy copies of `.off` (GameUI still reads them, so they stay until T-031). |
| `docs/GDD.md` | §3b text and step 4 trigger (van; first run uses r1s1_van1; ~45 s). §4.3 R-TRF-8..10. §4.6 van bullet, table row, camera-direction paragraph, new §4.6.1 van section. §4.11 van generator. §6.1 r1s1 ≈5.3 km. §9.1 items 1 and 5. §9.2 rows. Decisions D-33..D-36; D-14 and D-17 marked amended/superseded. |
| `docs/reports/T-021-game-designer.md` | D1 marked decided (D-P08); status done; follow-ups marked. |

## Van candidates (r1s1 westbound, all left side, 50 mph, at grade)

| id | atM | placement | detection zone | why (geometry only) |
|---|---|---|---|---|
| r1s1_van1 | 930 | verge | 780-930 | First stretch after the 40→50 change (759 m); 86 m before the M11 link merge. First-run spot. |
| r1s1_van2 | 2250 | verge | 2100-2250 | ~500 m from both Waterworks Corner slips |
| r1s1_van3 | 3450 | verge | 3300-3450 | 702 m after the on-slip, 344 m before the Crooked Billet off-slip, 709 m before the underpass |
| r1s1_van4 | 4962 | side-road mouth (service road 129660221) | 4812-4962 | After the underpass and Crooked Billet merge, 311 m before the finish |

Spacing 1320 / 1200 / 1512 m (≥ 800). All ≥ 400 m from the start. Sources: only this file's lanes, limits, exits, merges and route ways (OSM). No enforcement-site list was used.

## Design choices worth checking

1. **Seed:** vans use their own generator (run seed XOR `placementSeedSalt`), so vans never shift traffic draws (D-34). Time Trial's run seed is `trafficSeed`, so every Time Trial player meets the van at the same spot; this follows "drawn from the run seed" (security option 1) but in Time Trial the spot does not vary between runs. security-compliance: please confirm this is acceptable under rule 8; if not, the Time Trial seed for vans could add the run count, but that would make ranked times less comparable.
2. **First run** uses `r1s1_van1` directly instead of a fixed seed (same effect, no need to search for a seed value).
3. **Level `type: mobileSpeed` vs runtime `CameraType.mobileVan`:** the security conditions ask for `type: mobileSpeed`; the contract enum (`CoreContracts/RouteData.swift`) has `mobileVan`. The candidates sit in their own array (`mobileVanCandidates`), not in `cameras[]`, so the pipeline's camera decoding is untouched, and each record has `runtimeCameraType: "mobileVan"`. Architect: confirm, or add a mapping in the pipeline.
4. **Vans warn like fixed cameras in every mode,** including Clean Licence (they used to be silent "surprises"). This keeps step 4 of the tutorial and is fairer to young players. Spotting points in Clean Licence still apply.
5. **Traffic accel 2.0 m/s²:** today `updateSpeeds` uses `comfortableBrakeMps2` (3.0) as the speed-up limit. 2.0 is calmer urban traffic; the balancer can tune it.

## Not done / for the producer

- **Commit not made, and JSON not checked with `python3 -m json.tool`:** this agent has no terminal tool (only Read/Write/Edit/Grep/Glob). I checked every edited JSON region by reading it (brackets, commas, quoting). Please run `python3 -m json.tool` on the 5 JSON files, then commit in the worktree.
- `data/levels/r4_m11_southbound.json:33` `shopsNote` says "The J4 end at Charlie Brown's shares r1s1's shop slots" (shortened; internal note, but rule 23 says never). Outside my paths: next designer task.
- `docs/reports/T-007-game-designer.md` catalogue: `so_i_r1_02` still says pizza takeaway. Outside my paths.
- gameplay-engineer (T-024b): read `sizesMetres` (then delete `TrafficSizes.placeholder`), `following.accelMps2` in `updateSpeeds`, and `laneChange.laneOwnershipThreshold` in `publish`; decode both new keys in `TrafficTuning`.
- gameplay-engineer (T-020 / T-023 / T-025): decode `mobileVanCandidates` and `mobileVanRules`; place the van per GDD 4.6.1; tests listed in 4.6.1 "Detection".
- `tutorial.json` / platform-ui: step 4 now fires on the van (930 m on the first run).
- art-audio: van model and fictional livery (GDD 4.6.1); security-compliance checks the livery.
- security-compliance: approve the van wording in GDD 4.6.1 and the level file `mobileVanRules`.
- playtester-balancer: medal check from the T-021 review (bronze 220 s vs limit time 242 s) is unchanged; the van adds a possible +5 s penalty.

## Fix round 1 (security must 1, producer decision: per-run van seed in Time Trial)

- `enforcement.json`: `mobileVan.vanSeedSource` = { timeTrial: perRun, cleanLicence: runSeed, firstRun: firstRunCandidateId }; `_seedNote` uses the security wording (fresh UInt64 at run start, saved with run result and ghost, generator seed = vanSeed XOR placementSeedSalt); `cameraSources.mobileVan` "runSeed" -> "vanSeed" and `_mobileVanRule` points at `vanSeedSource` (no code reads either key today; grep of Packages found none).
- `r1_a406_westbound.json` `pickRule`: seed = vanSeed XOR salt; Time Trial text replaced with the exact §3 wording.
- GDD: §4.6.1 "Which spot" and §4.11 replaced with the §3 wording; D-33 rationale replaced; for consistency also 4.6 van bullet, §9.1 item 5 and D-34 now say van seed instead of run seed. Rule 8 unchanged; traffic still uses `trafficSeed`.
- `r4_m11_southbound.json` :23 description and :33 `shopsNote` say "Charlie Brown's Roundabout" in full; the :23 `osm` note no longer quotes the shortened OSM junction name (it says any sign text must use the full name or none).
- gameplay-engineer later: pass vanSeed into GameCore (no global RNG), store it in the run result and ghost; test that two Time Trial runs with different van seeds have identical traffic.
- Not checked with json.tool (no terminal): producer please lint `data/tuning/enforcement.json`, `data/levels/r1_a406_westbound.json`, `data/levels/r4_m11_southbound.json`.
