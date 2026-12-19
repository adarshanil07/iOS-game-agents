# T-023 Driving and contact (gameplay-engineer)

## Built
- `GameCore/Math/DMath.swift`: sin, cos, tan, atan, atan2, wrap built from + - * / and sqrt only (bit-identical on every device); pinned vectors and bit patterns tested.
- `GameCore/Driving/`: `CarStats` (cars.json, controls.json, ranked tuning), `PlayerDynamics` (R-DRV-1: constant acceleration to `topSpeedMps`, speed-sensitive steering, bicycle yaw with the car length as wheelbase and a grip cap, reverse after holding the brake), `PlayerDriver` (contact scrape/crash/wreck, respawn, wrong way, stuck, Reset button), `RoadEdges` (kerbs and side-road blocks), `Collision` (box overlap), `Simulation+Running`.
- `Simulation(setup:tuning:road:firstRun:)` builds the real `TrafficDirector(tuning:mphToMps:tags:)` (tags from `RoadGraph.sections` roads) and `CameraEnforcer(tuning:mphToMps:road:run:)`, `vanSeed` from `RunSetup`. Tick order: drive, traffic, police, contacts, wrong-way/stuck, `enforcement.updateTraffic`, enforcement step. `firstRun` is a new defaulted init parameter (first-run: no Coin fine, density x `trafficDensityFactor`, van = `mobileVanCandidateId`).
- Tickets: appended once to `penalties`, coin fine zeroed on the first run, `breaksChain` breaks the chain, `endsRun` ends the run with `.offence` and a `RunResult`. Contacts break the chain and clean stretch; Time Trial adds crash/wreck/reset time penalties from scoring.json.
- Enforcement (T-025 shoulds): far cameras skipped (2 x warning/detection distance), `EnforcementGeometry.segment` no longer allocates, a `locate` blip keeps the pass (no second ticket), D-42 unseen van pass gives no `cameraPassedLegally`.
- Road queries pass the real `pose.y`; `RoutePosition.lateralMetres` is not used for lanes.

## Decisions to check
1. **Barrier model.** There is no kerb query in `RoadQuerying`, so "off the road" (leading corners and side mid-points failing `locate` within `RoadEdges.toleranceMetres` = 0.5 m) is the barrier. That covers kerbs and side-road blocks. 0.5 m bridges the uncovered wedge on the outer side of polyline bends (T-022 road pieces are rectangles); at 0.05 m a lane bot was stopped mid-bend on 16 r1s1 side roads. A better fix is bend join patches in `RoadGraph` (T-022 owner).
2. Barrier contact: severity from the speed into the barrier (not the full speed), contact event only when it starts, the car slides along it.
3. **No coast drag in the data.** Releasing the pedals keeps the speed. `CarsTuning.Car.coastDecelMps2` is read if present; game-designer should add it to `cars.json`.
4. Reverse: hold brake at 0 m/s for `holdBrakeWhenStoppedSeconds`; reverse acceleration is `accelMps2`, roll-to-stop uses `brakeMps2`.
5. Time Trial penalties (crash, wreck, reset) are recorded at the event; T-026 should not add them again. Nothing else of scoring is done (near misses, clean stretch metres, finish, coins, medals, xp are T-026).
6. View cone for traffic spawning: half angle = `view_camera.json: chase.verticalFovDegreesAtTopSpeed` in radians, range = `spawnAheadMinMetres`.
7. Traffic runs during the countdown (cars exist at GO). Signals list stays empty (T-024b).
8. `SimulationTests.swift` (qa-owned) now uses section `t1s1`: Time Trial on r1s1 requires van candidates and `StraightRoad` has none.

## Data findings (for the map pipeline owner)
- Two r1s1 through-streets are side roads from both ends (`sd184799116_209249_b` with `sd22560443_450555145_f`, and `sd38197307_450555153_b` with `sd456803103_12091914708_f`): the other direction's road is drivable where the block should be, so the 200 m block never stops the car there. The test names them as exempt and caps the count at 4.
- Every other side road stops the car at its `drivableLengthMetres` +-5 m (37 roads, many shorter than 200 m by R-SIDE-2).
- Traffic spawns only on the player's current road piece (TrafficAI), so r1s1 carries little traffic until T-024b.

## Tests
`Tests/GameCoreTests/Driving*`: DMath, R-DRV-1 (3 cars), R-DRV-2..6, kerbs, all r1s1 side roads, whole-route bot, cam1/cam2 never flash, traffic identical across van seeds, first-run rules, endsRun, unseen van, locate blip, far cameras, 3-minute replay digest (every second). The replay digest is not pinned to a literal because it depends on every tuning file; it is compared run against run and through JSON save/load.
