# T-003 Architecture, contracts and starter project: report
owner: technical-architect · 2026-12-19

## What was delivered
- `docs/ARCHITECTURE.md` (draft v1): iOS 26.0 minimum, modules and dependency rules, contracts, threading, deterministic 60 Hz simulation, rendering, tuning and route data, map pipeline, save format, competitive switch, ads protocol, age assurance / R-05 plan, budgets, risks.
- Contracts in code: `Packages/GameCore/Sources/CoreContracts/**`, `Packages/GameWorld/Sources/GameWorld/Contracts/**`, `Packages/GameServices/Sources/GameServices/Contracts/**`, map sanitiser in `tools/MapPipeline/Sources/MapPipelineCore/{TagFilter,Secrets,Audit,Projection}.swift`.
- Starter project: `LondonDrive.xcodeproj` (app + UI tests, folder-synchronized), packages GameCore (6 targets + CoreTestSupport), GameWorld, GameServices, GameUI, WorldAssets, `Config/*.xcconfig`, `.gate-scheme` = `LondonDrive`. Launches an empty RealityView placeholder (road strip, grass, box car).
- Gate: `SIM="iPhone 17 Pro" scripts/gate.sh` passes (24 tests on the simulator incl. the XCUITest launch smoke test; GameCore `swift test` on the Mac). `tools/MapPipeline`: `swift test` 7/7.
- Decisions D-A01 to D-A08 in `docs/DECISIONS.md`.

## Things the producer must act on
1. **Gate simulator changes:** iOS 26.0 apps cannot run on the iOS 18.2 simulators (iPhone 16 family). Use `SIM="iPhone 17 Pro"`; parallel tasks `"iPhone 17"` and `"iPhone Air"`. The `[all]` lesson in `docs/LESSONS.md` that says "no iPhone 17 simulator" is out of date (iPhone 17 / 17 Pro / Air exist on iOS 26.1); please update it.
2. **Project created from the command line**, not from Xcode's New Project window (the user is asleep). It builds and tests with xcodebuild. When the user next opens it in Xcode: if Xcode offers to convert to the JSON project format, decline for now (D-A03) and tell the architect.
3. **`data/routes/` folder reference:** once the map pipeline task writes the first route file, the architect adds `data/routes` as a bundle folder reference (5-minute follow-up, listed as T-020b below). Until then the app bundles `tuning/` only.
4. **security-compliance review** of ARCHITECTURE.md is still needed (T-003 acceptance): sections 8 (pipeline, TfL key), 9 (saves), 10 (switch), 11 (ads, age assurance, R-05 approach).
5. The riskiest item (rendering 4.4 km of 1:1 London at 60 fps on an iPhone 13) was not prototyped on a branch (I may not switch branches). T-027 below starts with a perf spike; the route schema is marked v1 until it reports.

## Vertical slice task breakdown (GDD §9.1)
IDs are proposals (T-020+); the producer renumbers as needed. "GE-A"/"GE-B" are two gameplay-engineer copies. Paths never overlap between tasks that can run at the same time. Every task: gate passes, code-reviewer approves.

### Wave 1 (start now; 3 code tasks in parallel, plus data and art)
**T-020 Map pipeline: fetch and build r1s1**: owner gameplay-engineer (GE-A) · depends T-003
paths: `tools/MapPipeline/Sources/map-pipeline/**`, `tools/MapPipeline/Sources/MapPipelineCore/Build/**`, `tools/MapPipeline/Sources/MapPipelineCore/Fetch/**`, `tools/MapPipeline/Tests/MapPipelineCoreTests/Build*`, `data/routes/**`
spec: docs/ARCHITECTURE.md §7.2, §8; GDD §3.2, §4.2, §6.1
acceptance:
- `map-pipeline fetch --section r1s1` caches OSM under `build/map-cache/r1s1/`; `build --section r1s1` writes `data/routes/r1s1.route.json` that `TuningLoader.loadRoute("r1s1")` decodes.
- Lanes, limits, junction links, signals, cameras (both r1s1 fixed cameras, `origin: osm`), buildings, shop slots (spinOffId only), cover zones for the M11 link flyovers.
- Every side road and slip is cut at `world.json: sideRoads.drivableLengthMetres` (or before the next junction, not below `minDrivableLengthMetres`) with a `blockKind`; a test checks each one.
- Same inputs give byte-identical output (test). File ≤ 4 MB.
- `map-pipeline audit --banned <internal list> data/routes/*` exits 0. No shop/brand/operator name in the file.
- No TfL call in the slice (TfL layers are v1); the key is never read.
- security-compliance reviews (map data, names).

**T-020b Bundle route files**: owner technical-architect · depends T-020
paths: `LondonDrive.xcodeproj`
acceptance: `data/routes` copied into the app bundle as `routes/`; gate passes.

**T-021 Map-data verification for r1s1**: owner game-designer · depends none (parallel with T-020)
paths: `data/levels/r1_a406_westbound.json`, `docs/reports/T-021-game-designer.md`
spec: GDD §6.1 notes, §9.1 item 1; docs/SECURITY.md rule 8
acceptance:
- Every r1s1 field marked `verified: false` is checked against current OSM (Overpass) and either set `verified: true` or corrected with the OSM id as evidence: start and finish points, section length along the centreline, lane counts per stretch, speed-limit change points, camera positions and **facing** for `r1s1_cam1`/`r1s1_cam2`, every side road and slip leaving the section (list with OSM ids), the Charlie Brown's flyover layers.
- Shop slots: confirm position and category; no real names added to the file.
- Medal times in `modes.json: medals.timeTrial.r1s1` re-derived from the verified length.
- Report lists any OSM gap that needs a design placement.

**T-024 Traffic AI**: owner gameplay-engineer (GE-B) · depends T-003
paths: `Packages/GameCore/Sources/TrafficAI/**`, `Packages/GameCore/Tests/TrafficAITests/**`
spec: GDD §4.3, `traffic.json`
acceptance:
- `TrafficDirector` implements `TrafficModel`; `TrafficTuning: TuningFile` for `traffic.json` lives in TrafficAI.
- Tests on `StraightRoad`: density per lane-km, `maxActiveVehicles`, spawn only outside the `ViewCone` and in the spawn window, despawn behind, lane speed factors ± jitter, time headway, lane-change gaps, never into the player alongside, spin and recover after contact, buses only on bus routes.
- Same seed → identical vehicle list after 10,000 ticks (digest test); draws only from the passed generator.
- Step time for 40 vehicles < 0.5 ms on the Mac (benchmark test, logged).

**T-028 GameUI app frame, controls and HUD**: owner platform-ui-engineer · depends T-003
paths: `Packages/GameUI/Sources/GameUI/**`, `Packages/GameUI/Tests/GameUITests/**`, `App/**`
spec: GDD §3.3, §3.5, §3b, §4.8 Time Trial, §9.1 items 3, 7, 8, 11; `controls.json`, `hud.json`, `tutorial.json`
acceptance:
- Drag steer (left half) + GAS/BRAKE pedals produce `PlayerInput` with dead zone and return-to-centre from `controls.json` (unit tests on the pure input processor).
- HUD from `HUDSnapshot`: speed (mph), limit, timer, penalties, points, chain, camera warning (colour-blind safe modes from `hud.json`), wrong-way and reset prompts.
- Countdown, pause (resume, restart, quit), results screen (time, penalties, points, Coins, medal), settings (Reduce Motion, haptics, colour-blind mode).
- Tutorial steps 1 to 4b from `tutorial.json`, driven by `GameEvent`s.
- Works against a fake `RunSessionDriving` (in the test target) until T-027 lands; previews use it too.
- Landscape screenshots of HUD and results in `docs/reports/screens/`.

**T-030 Slice art: Nippy, traffic set, cameras, signs, fascias**: owner art-audio · depends T-003
paths: `Packages/WorldAssets/Sources/WorldAssets/Resources/**`, `docs/CREDITS.md`
spec: GDD §6.3, §6.6, §8; docs/SECURITY.md rules 1-11
acceptance:
- Nippy (fictional, true-size bounding box from `cars.json`), 5 traffic placeholder types from `traffic.json: mix`, yellow fixed speed camera, UK sign faces used on r1s1 (OGL, Crown copyright line), unbranded shop fascia set, road and kerb textures; USDZ, shared materials, triangle budgets per ARCHITECTURE §12.
- Every file listed in `manifest.json` and `docs/CREDITS.md` with licence and source. security-compliance reviews.

### Wave 2 (after wave 1 frees the owners)
**T-022 Road network**: owner gameplay-engineer (GE-A) · depends T-020 (or a hand-made fixture route file)
paths: `Packages/GameCore/Sources/RoadNetwork/**`, `Packages/GameCore/Tests/RoadNetworkTests/**`
acceptance: `RoadGraph` implements `RoadQuerying` over one or more `RouteSectionData`; tests on a small fixture file in the test target and on `r1s1.route.json`: locate/pose round trips within 1 cm, successors through junctions, limit lookup, signal lookup, LOS blocked by a building and a flyover deck, cover zones, route position and route yaw; `locate` < 20 µs average.

**T-025 Fixed speed cameras**: owner gameplay-engineer (GE-B) · depends T-003
paths: `Packages/GameCore/Sources/Enforcement/**`, `Packages/GameCore/Tests/EnforcementTests/**`
spec: GDD §4.6 (fixed speed only), `enforcement.json`
acceptance: `CameraEnforcer` handles fixed speed cameras: tolerance rule (limit 50 → offence above 57 mph; 56.9 legal, test), trigger when the car's front crosses the line, warning distance and beeps, flash, `maxTicketsPerPass`, only the carriageway it enforces, `cameraPassedLegally`. Other camera types return no events (v1 tasks).

**T-029 Saves and feel**: owner platform-ui-engineer · depends T-003
paths: `Packages/GameServices/Sources/GameServices/**` (not `Contracts/`), `Packages/GameServices/Tests/GameServicesTests/**`
spec: ARCHITECTURE §9; GDD §8, §9.1 items 9, 10; `feel.json`; docs/SECURITY.md §6
acceptance: `FileSaveStore` (actor) with HMAC envelope, atomic write, backup, per-field repair (tests: tampered MAC, out-of-range Coins, missing file, corrupt JSON, migration stub); `FeelPlayer` maps the slice events (GO, accelerating, high speed, near miss, chain, scrape, crash, wreck, camera warning, flash, finish, medal) to Core Haptics + AVFoundation cues from `feel.json`, with haptics toggle and Reduce Motion variants; placeholder sounds from WorldAssets.

### Wave 3
**T-023 Driving and contact**: owner gameplay-engineer (GE-A) · depends T-022
paths: `Packages/GameCore/Sources/GameCore/Driving/**`, `Packages/GameCore/Sources/GameCore/Math/**`, `Packages/GameCore/Sources/GameCore/Tuning/**`, `Packages/GameCore/Sources/GameCore/Simulation.swift`, `Packages/GameCore/Tests/GameCoreTests/Driving*`
spec: GDD §4.1, §4.2; `cars.json`, `world.json`, `controls.json: reverse`
acceptance: R-DRV-1 to R-DRV-6 each have a test (acceleration ±5%, scrape/crash/wreck thresholds, respawn placement, wrong-way and stuck resets); kerbs block; side-road blocks stop the car at 200 m ±5 m on every r1s1 side road; `DMath` sin/cos/atan2 with pinned vectors; Simulation wires TrafficAI and Enforcement; determinism digest test over a recorded 3-minute input log.

**T-027 World rendering and RunSession**: owner gameplay-engineer (GE-B) · depends T-020, T-023 (can start on the stub Simulation)
paths: `Packages/GameWorld/Sources/GameWorld/**` (not `Contracts/`), `Packages/GameWorld/Tests/GameWorldTests/**`
spec: ARCHITECTURE §5, §6; GDD §3.4, §8, §9.1 items 1, 9; `view_camera.json`
acceptance: **perf spike first** (report frame time, draw calls and triangles for r1s1 in `docs/reports/T-027-gameplay-engineer.md` before building more); route meshes from `r1s1.route.json` (both carriageways, markings, signs, buildings, unbranded fascias, flyovers at Charlie Brown's); `RunSession` implements `RunSessionDriving` (accumulator, input log, observers, interpolation); chase camera with Reduce Motion; speed lines and flash effects; approval screenshot of Charlie Brown's Roundabout and flyovers in `docs/reports/screens/`.

### Wave 4
**T-026 Scoring, Time Trial and economy**: owner gameplay-engineer (GE-A) · depends T-023, T-025
paths: `Packages/GameCore/Sources/GameCore/Scoring/**`, `Packages/GameCore/Sources/GameCore/Modes/**`, `Packages/GameCore/Sources/GameCore/Economy/**`, `Packages/GameCore/Sources/GameCore/Simulation.swift`, `Packages/GameCore/Tests/GameCoreTests/{Scoring,Modes,Economy}*`
spec: GDD §4.4, §4.5, §4.8 Time Trial, §5; `scoring.json`, `modes.json`, `economy.json`, `enforcement.json: ticketEffectByMode`
acceptance: GDD worked example (chain 5, 0.6 m, 33 m/s → 225) as a test; near miss once per vehicle per pass; distance, speed bonus, clean stretch, finish points; crash/wreck/reset/ticket time penalties and Coin fines (never below 0); time cap "Out of time"; medals from `modes.json`; Coins/XP formula; `Economy.apply(result, to: SaveGame)`.

**T-031 Slice integration**: owner platform-ui-engineer · depends T-026, T-027, T-028, T-029
paths: `App/**`, `Packages/GameUI/Sources/GameUI/**`
acceptance: real `RunSession`, `FileSaveStore`, `FeelPlayer` wired in `AppServices`; first launch goes straight into the r1s1 Time Trial with the tutorial; Coins and r1s1 best time persist across launches; works in airplane mode; no ads, purchases or analytics.

**T-032 Slice QA**: owner qa-engineer · depends T-031
paths: `UITests/**`, `Packages/GameCore/Tests/CoreTestSupport/**`, `Packages/GameCore/Tests/GameCoreTests/Replay*`, `docs/reports/T-032-qa-engineer.md`
acceptance: replay test (recorded input log → same final digest, twice and across a fresh process); every tuning file decodes; UI smoke test drives countdown → GO → pause → quit; both competitive states build and pass (`COMPETITIVE_CONDITION=NINE_PLUS_BUILD`); name audit on the built `.app` with the internal banned list = 0 hits; device check on an iPhone 13-class phone against ARCHITECTURE §12 (with the user's signing set up); screenshots.

### Parallel plan
| Wave | GE-A | GE-B | platform-ui | non-code |
|---|---|---|---|---|
| 1 | T-020 map pipeline | T-024 traffic | T-028 UI app frame | T-021 verification (designer), T-030 art |
| 2 | T-022 road network | T-025 cameras | T-029 saves + feel | T-020b (architect) |
| 3 | T-023 driving | T-027 rendering | (T-028 polish) | security review of T-020/T-030 |
| 4 | T-026 scoring/modes | (T-027 polish) | T-031 integration | T-032 QA |

## Fix round 1 (code review + security review T-003)

| # | Finding | Result |
|---|---|---|
| CR1 / SEC M1 | `audit` failed open | fixed: `NameAudit.run` + `BannedNames.load` throw on missing/empty list, no paths, missing/unreadable path, no files (CLI exit 2); recursive (hidden files, bundles); bytes read as lossy UTF-8 + UTF-16 LE/BE; prints files scanned; 7 tests |
| CR2 | `Digest.of` returned 0 | fixed: non-finite floats as strings, other failures trap; pinned digest (independently computed in Python) + NaN/inf tests |
| CR3 | Codable shape untested | fixed: `StringIdentifier` and `VehicleID` encode as single values; hand-written route JSON fixture (`CoreTestSupport/Fixtures.swift`) decodes; `SaveGame` round-trip + plain-string check; format-version rejection |
| CR4 | AI tests had no assertions | fixed: stub tests assert no events, no vehicles/units, no ids taken, no RNG draws; fake road tested in new `CoreTestSupportTests`; `RoadGraph` gained `routeLengthMetres`/`startPose` from route data, tested |
| CR5 | literals for size and "start" | fixed: `CarsTuning` (cars.json) gives size (length, width, height; the old literal had width/height swapped); `RoadQuerying.startPose` (contract addition) gives spawn |
| CR6 | float countdown | fixed: integer ticks; test proves GO on exactly tick 180 and the 2, 1 announcements |
| CR7 | Simulation doc | fixed in both doc comments: `try Simulation(setup:tuning:road:)` (init now throws `DataError`) |
| CR8 | D-A08 not true | fixed: `App/Competitive/` compile gate, `BuildFlags.leaderboards()`, `AppServices.slice` second guard + test; 9+ build verified to contain no `CompetitiveServices` symbols |
| CR9 | decode validation | fixed: `TickRate` rejects hz <= 0; `PlayerInput` decodes through the clamp and rejects unknown button bits |
| CR10 | NameAudit limits, accumulator | fixed: limits documented in code and ARCHITECTURE §8; tests for what it catches (case, whole word, "A&Z", binary, UTF-16) and pinned misses; accumulator ignores NaN/inf/negative frames |
| SEC M2 | list in docs/reports | fixed: ARCHITECTURE §8 + D-A09; audit default `secrets/banned-names.txt`; hits printed as entry numbers, not names |
| SEC M3 | destination tags, POIs | fixed: `TagFilter.classify` (POIs never `.highway`), `filter(.highway)` backstop, destinations rewritten to spin-offs or dropped (dropped without the list); POI-node test |
| SEC M4 | save restore | documented as binding rule in ARCHITECTURE §9 (no save code yet) |
| SEC M5 | consent fail closed, age band in memory | documented as binding rules in ARCHITECTURE §11 (slice stub unchanged: no significant change exists) |

**For the producer:** running the new audit against the designer's `secrets/banned-names.txt` reports list entry #35 in `data/levels/r1_a406_westbound.json` (game-designer's file). It is either a real name in level data or a list entry that is an ordinary word; the designer should check it (I did not open the list).
