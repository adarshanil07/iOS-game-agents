# T-090 Milestone 2 design (game-designer)
owner: game-designer · 2026-12-20 · direction D-P18 · GDD section 12 (new), 1, 2, 4.1, 5, 10, 11 updated

## 1. What M2 changes, in one paragraph
The slice drives like a cursor on rails: constant acceleration, no slip, a yaw-rate clamp for grip, and a 4:35 run at 50 mph. M2 makes it a driving game. A dynamic bicycle model with tyre slip, weight transfer, ABS, handbrake and three assist levels. A camera that shows weight and speed. Traffic that comes in readable groups you can thread. A loop that rewards close, fast, clean driving (near-miss tiers, an unbanked chain pot, slipstream, boost). Time Trial becomes a pace mode, so a run is about 3 minutes on the same 1:1 map. Roads get the furniture that makes r1s1 read as the A406, each item checkable against OSM. Police stays out of M2.

## 2. Decisions (logged in GDD section 10 as D-46 to D-53)
| Id | Decision | Why (short) |
|---|---|---|
| D-46 | **Run length: Time Trial is the pace mode.** Speeding between cameras is allowed, tickets cost 10 s (was 5), crash 5 s (was 3), wreck 8 s (was 5). Medal = limitTime / pace factor (gold 1.55, silver 1.37, bronze 1.17) + 3 s start + 4 s per player-enforcing camera, rounded up to 5 s. Cap = max(bronze × 1.4, limitTime × 1.3). r1s1: 165 / 185 / 215 s, cap 320 (was 255 / 270 / 310, cap 435). Clean Licence keeps legal medals. | See section 3 |
| D-47 | Dynamic bicycle model, 4 substeps per 60 Hz tick, Double + DMath, assists default casual | Weight and grip need slip angles and load transfer; determinism keeps ghosts, ranked and later multiplayer |
| D-48 | Collisions classify on the normal closing speed, impulse response, no mechanical damage | Glancing touches must be scrapes; damage punishes weaving and the cartoon tone |
| D-49 | Boost moves to M2; new slipstream and chain pot | Closes the weaving loop: risk (unbanked pot) against reward (boost, points) |
| D-50 | Seeded traffic platoons with open stretches, a guaranteed threadable line and stricter predictability | Rhythm and fairness make close passes fun; an even spread gives either empty roads or walls |
| D-51 | Shake the Tail not in M2; first after M3 | Police AI must be tuned against the final handling |
| D-52 | M2 garage = choose one of three starters | Shows the model's range (front-drive hatch, rear-drive saloon, tall van) without the v1 economy |
| D-53 | Handbrake in M2, drift points later | r1s1 has few corners that reward drifting |

## 3. Run length (T-070 F3, T-073 A4/A5): the decision and its reasoning
Options looked at:
- A. Accept 4 to 5 min. No work, but the run stays a 50 mph cruise: the user's "tacky" complaint is about exactly this.
- B. End r1s1 at 2.7 to 3.5 km. Hits 2 to 3 min at legal speeds but cuts the route before Crooked Billet (the underpass and the lane-drop skill), and needs a new finish, level data and leaderboard length. Still a 50 mph cruise.
- C. Add a short variant. Most work, one more board, same cruise.
- **D (chosen). Pace Time Trial.** No map change. The brief already says Time Trial is "as fast as you can" with tickets as penalties; the D-44 "no medal needs speeding" rule was mine, and T-073 showed it was already false in practice (reckless 100% gold). D makes that honest: the open road is for pace, each camera is a brake zone (slowing from 76 to 57 mph for about 300 m costs about 3 s; a ticket costs 10 s and 100 Coins), and legal driving keeps its own mode (Clean Licence, legal medals). It also gives the new brakes, ABS and weight transfer something to do every run.

Expected run times on r1s1 (5289.78 m, limitTime 242.6 s): gold ≈ 2:45 (76 mph average), silver ≈ 3:05, bronze ≈ 3:35; a driver at exactly the limit takes about 4:05 to 4:25 and finishes with no medal (cap 5:20, so never "Out of time"). The 2 to 3 minute target becomes "about 3 minutes" for r1s1; shorter sections (r2s1 at 1:30 gold) sit inside it.

Things the producer should know:
- **Tone.** Time Trial now rewards speeding on a real road between cameras. The brief already has speed bonuses, police chases and "as fast as you can", and the rating target is 13+, so I judged it in scope. If the user wants legal-only Time Trial, revert D-46 in `modes.json` (formula and the four values per section are in `_superseded`) and accept option A.
- **Economy.** Near-miss and speed-bonus points rise at pace, so Coins per run will go above 600. monetization-strategist and the balancer (T-101) should check `economy.json: runPayout`. I did not change it.
- **Existing tests.** Medal and penalty tests read tuning; the UI smoke test only asserts the autopilot (about 273 s) does not run out of time, and the new cap is 320 s. No test I found hard-codes 255 / 270 / 310 / 435.
- Other sections use cameraCount 0 until their cameras are verified; all values are provisional until the T-101 sweep on the new model.

## 4. Research (genre expectations, nothing copied)
- Open-world racers keep a realistic physics base and make it approachable through optional assists such as braking and stability help ([PC Gamer on Forza handling](https://pcgamer.com/the-secrets-behind-the-exquisite-handling-of-forza-motorsport)). The NFS series aims at arcade handling that players can tune towards grip or drift ([EA, NFS Heat handling model](https://ea.com/games/need-for-speed/need-for-speed-heat/news/under-the-hood-the-handling-model)). Taken: three assist levels over one model; the default never spins.
- Countersteer assist that temporarily raises turn rate and wheel angle when the player catches a slide ([BeamNG developer post](https://beamng.com/posts/1098657/)). Players complain when an assist fights them ([itch.io comment](https://itch.io/post/7697723)). Taken: `counterSteerBoost` helps the player's own correction; the stability yaw torque only acts past half the slip limit. There is academic work on assists for less experienced players ([Chalmers thesis](https://odr.chalmers.se/bitstream/20.500.12380/300507/1/CSE%2019-64%20Orell%20Uddeborg.pdf)).
- Highway traffic racers: dodging traffic is the core, and simple controls are what players praise; floaty, imprecise steering and unfair spawns are what they complain about ([NWR review of a mobile highway racer](https://www.nintendoworldreport.com/review/66711/carx-highway-racing-switch-review), [store listing](https://apps.apple.com/app/id1236730191)). Taken: a steering response curve, an anchor that follows the finger, readable traffic with no spawns in view (already in R-TRF-2) and a threadable line in every group.

## 5. Tuning changed (all JSON hand-checked; please run `python3 -m json.tool` on each, I have no terminal)
| File | Change | Code impact now |
|---|---|---|
| `cars.json` | New `handling` block (model, longitudinal, weight transfer, tyres, aero, handbrake, assists, surfaces, classDefaults, starterTargets); `contact.impulseM2` | None until T-092 (new keys; Codable ignores them) |
| `controls.json` | `steeringM2`, `handbrakeButton`, `assistsSetting`; boost button scope M2 | None until T-092 / T-097 |
| `view_camera.json` | `chase.m2Dynamics` | None until T-096 |
| `feel.json` | `eventsM2`, `continuousM2`, new `reduceMotion` keys | New keys in `reduceMotion`: check that its decoder ignores unknown keys (T-096 if not) |
| `scoring.json` | `nearMissTiersM2`, `chainPotM2`, `slipstreamM2`; **penalties crash 5, wreck 8, ticket 10** | Penalties apply at once (values read from tuning) |
| Fix (ticket live) | `enforcement.json` | `ticketEffectByMode.timeTrial.timePenaltySeconds` 5 -> 10 (the live value); dead `scoring.json` `ticketTimePenaltySeconds` removed, `_ticketNote` points to enforcement.json; GDD 4.6.1 and section 8 "+5 s" -> "+10 s" | Other modes already match GDD 4 (STT fine + notoriety, CL ends run, Free Roam flash only) |
| `boost.json` | Scope M2, `fillPerSecondSlipstream` 8 | None until T-095 |
| `traffic.json` | `massKgByType` (pure type → kg map, note kept outside), `flowM2`, `predictabilityM2` | None until T-092 / T-098 |
| `modes.json` | **D-46 formula and all Time Trial medal values** | Applies at once |
| `world.json` | `roadFurnitureM2` (markings, studs, central reservation, columns, headroom, signs); marking sizes `verified: false` | None until T-093 |

Superseded keys to remove after the code moves (T-100): `controls.json: steering`, `cars.json: contact.crashSpeedRetainedFraction / crashSpinSeconds`, the M2 suffix blocks once folded in.

## 6. Roads: why these 16 items (GDD 12.4)
The A406 reads as the A406 from: a wide dual carriageway with a hard central barrier; the Charlie Brown's Roundabout stack (two levels of viaducts over a ground-level ring, M11 viaducts alongside); the weaving section where 5 lanes split at Waterworks Corner; the Crooked Billet underpass; green primary-route signs with real destinations; red and amber studs; dense lighting columns. All of it is either in our OSM-backed level data already (lanes, layers, way ids) or is a UK standard (studs, markings, headroom) that a reviewer can check. Gantries, column placement and barrier type are not in OSM, so they come only from the T-094 reference survey, and nothing is invented where the survey is silent. Item 15 is an audit: the M1 bots stopped at signals inside the Crooked Billet underpass (4.29 to 4.36 km), which looks like roundabout signals snapped onto the lower road.

## 7. Proposed M2 tasks (for TASKS.md)
Waves run in order; at most 3 tasks at once inside a wave, with no shared paths. Every task passes the gate (CLAUDE.md); asset tasks also need security-compliance.

**Wave 0 (alone)**
```
## T-091 M2 contracts
owner: technical-architect · status: todo
paths: Packages/GameCore/Sources/CoreContracts/**, Packages/GameWorld/Sources/GameWorld/Contracts/**, docs/ARCHITECTURE.md
depends: T-090
spec: docs/GDD.md#12-milestone-2-m2-from-slice-to-game
acceptance:
- PlayerInput gains handbrake and boost; the car selection reaches the run
- Run state publishes per tick: long/lat accel (g), front and rear slip fraction, rear slip angle, ABS active, handbrake, surface; chain pot, slipstream state, boost meter; contact events carry the normal closing speed and the near-miss tier
- RoadData gains furniture and surface types (barrier, stud, column, sign, gantry, marking kinds, surface regions)
- ARCHITECTURE 5.3 rewritten for D-47 (substeps, determinism); gate passes with stubs
```
**Wave 1**
```
## T-092 Driving model M2
owner: gameplay-engineer · paths: Packages/GameCore/Sources/GameCore/Driving/**, Packages/GameCore/Sources/GameCore/Math/**, Packages/GameCore/Sources/GameCore/Tuning/**, Packages/GameCore/Sources/GameCore/Simulation.swift, Packages/GameCore/Tests/GameCoreTests/Driving*
depends: T-091 · spec: GDD 12.1, 12.2 (steering), cars.json handling, controls.json steeringM2
acceptance:
- R-DRV-M2-1 to 12 each have a test; starterTargets met within tolerances for nippy, saunter, errand and ranked tuning
- Impulse contact (12.1.4): the 10-degree barrier test is a scrape keeping >= 90% speed; heavier vehicles push harder
- Same inputs give a bit-identical state after 10,000 ticks; the per-tick benchmark stays within its budget
- Existing driving, contact and autopilot tests pass, or a test that encodes old kinematic behaviour is updated with QA's agreement (no weakening)

## T-093 Road geometry and furniture data for r1s1
owner: gameplay-engineer (second copy) · paths: tools/MapPipeline/**, data/routes/**
depends: T-091 · spec: GDD 12.4, world.json roadFurnitureM2
acceptance:
- Route data carries items 1 to 16 of GDD 12.4 (rule-placed where the survey is not in yet)
- Top-down export per 500 m with OSM centrelines overlaid in docs/reports/screens/T-093-*.png; centreline error <= 1.0 m
- Marking sizes checked against the Traffic Signs Manual Chapter 5; findings in docs/reports/T-093-*.md for the designer to set verified
- Signal audit (item 15) done and explained

## T-094 r1s1 reference survey, road furniture kit, driving sounds
owner: art-audio · paths: Packages/WorldAssets/Sources/WorldAssets/Resources/**, docs/CREDITS.md, docs/reports/T-094-art-audio.md
depends: T-090 · spec: GDD 12.4, 12.7
acceptance:
- Survey per 250 m of r1s1: barrier type, column placement, gantries, sign legends, kerbs, noise barriers, each with an openly licensed photo link and licence (reference only)
- Low-poly kit: steel barrier, column, gantry, sign blanks, studs, chevron and arrow decals; sign faces from gov.uk images (OGL) with the Crown copyright line
- Sounds: tyre squeal, skid, rumble, near-miss whooshes by tier, slipstream wind, chain bank and lost, handbrake; all CC0 / CC-BY or original, credited; security-compliance approves
```
**Wave 2**
```
## T-095 Scoring loop M2: tiers, chain pot, slipstream, boost, D-46 medals
owner: gameplay-engineer · paths: Packages/GameCore/Sources/GameCore/Scoring/**, Packages/GameCore/Sources/GameCore/Modes/**, Packages/GameCore/Sources/GameCore/Tuning/**, Packages/GameCore/Sources/GameCore/Simulation.swift, Packages/GameCore/Tests/GameCoreTests/{Scoring,Modes,Boost,Slipstream}*
depends: T-092 · spec: GDD 12.5, 4.9, 5 (M2 bullet)
acceptance:
- The two chain-pot tests in GDD 12.5 pass; tiers match nearMissTiersM2 boundaries (1.0, 0.5, 0.25 m)
- Slipstream starts after fillSeconds and ends at once when a condition fails; boost fills from near misses and slipstream
- Medal values read from modes.json; a test checks r1s1 165 / 185 / 215 / 320 against the formula

## T-096 Camera and world feel M2
owner: gameplay-engineer (second copy) · paths: Packages/GameWorld/Sources/GameWorld/Camera/**, Packages/GameWorld/Sources/GameWorld/Effects/**, Packages/GameWorld/Sources/GameWorld/Run/VehicleSync.swift, Packages/GameWorld/Tests/**/{Camera,Effects}*
depends: T-092 · spec: GDD 12.3, 12.7, view_camera.json m2Dynamics, feel.json eventsM2 / continuousM2
acceptance:
- Every 12.3 behaviour and 12.7 row (world side) works, with its Reduce Motion version
- Body roll and pitch, skid marks (max 200 segments), tyre smoke; 60 fps held on the r1s1 benchmark
- Screenshots: slide, braking dive, boost FOV, near-miss nudge, in docs/reports/screens/T-096-*.png

## T-097 Controls, HUD, settings, starter pick, haptics and audio M2
owner: platform-ui-engineer · paths: Packages/GameUI/Sources/GameUI/**, Packages/GameUI/Tests/GameUITests/**, App/** (not App/Competitive/**), Packages/GameServices/Sources/GameServices/**, Packages/GameServices/Tests/GameServicesTests/**
depends: T-091, T-094 (sounds) · spec: GDD 12.2, 12.5 (HUD), 12.6, 12.7 (sound and haptic columns)
acceptance:
- Handbrake and boost buttons; steering curve, anchor follow, sensitivity and assists settings saved
- HUD: chain pot, boost meter, slipstream icon, lane-ends hint; no overlap on iPhone SE to Pro Max and iPad
- Starter pick with stat cards from cars.json; haptics toggle respected by every new pattern
```
**Wave 3**
```
## T-098 Traffic flow M2
owner: gameplay-engineer · paths: Packages/GameCore/Sources/TrafficAI/**, Packages/GameCore/Tests/TrafficAITests/**
depends: T-092 · spec: GDD 12.5, traffic.json flowM2 / predictabilityM2
acceptance:
- Platoons and open stretches from the seeded generator; average density unchanged (+-5% over 5 km)
- Every group on the pinned r1s1 seed leaves a threadable line; no lane change into the player under 2.0 s TTC; T-072 fair merge kept

## T-099 Road furniture rendering
owner: gameplay-engineer (second copy) · paths: Packages/GameWorld/Sources/GameWorld/Geometry/**, Packages/GameWorld/Sources/GameWorld/Run/{PropStreamer,SceneModels,MaterialMerge,DrawEstimate}.swift
depends: T-093, T-094 · spec: GDD 12.4
acceptance:
- Items 1 to 16 visible and pass / fail checked at the named points; screenshots in docs/reports/screens/T-099-*.png
- Draw calls and frame time inside the T-027 budget; no seams or kerb gaps (QA-A1)

## T-100 Level data from the survey; tuning clean-up
owner: game-designer · paths: data/levels/r1_a406_westbound.json, data/tuning/**, docs/GDD.md
depends: T-093, T-094 · acceptance: per-stretch furniture overrides from the survey; marking verified flags; superseded keys removed; JSON valid
```
**Wave 4:** T-101 playtester-balancer sweep on the new model (medal rates against GDD 6.2, Coins per run, pro against casual at most 2% apart, gold on the pinned seed by a skilled bot), then T-102 QA M2 plus reviews, then the build for the user's TestFlight upload.

Cut line if M2 runs long: T-099 items 13 and 14 (gantries, columns), then slipstream, then the starter pick. Never cut: driving model, camera, lane counts and structures, D-46.

## 8. Later (parked, in order)
1. Shake the Tail (police, heat 1 to 5) after M3 (D-51). 2. r1s2 and full-route r1. 3. Drift points (D-53). 4. Clean Licence, Free Roam, Goals, XP, upgrades, buying cars (v1). 5. Wet roads and weather. 6. Far chase, bumper, look-back cameras; mirror layout. 7. Cosmetic dents (only if the security and tone review agrees).
