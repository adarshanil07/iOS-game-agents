# T-025 Speed cameras and mobile van (gameplay-engineer)

Paths: `Packages/GameCore/Sources/Enforcement/**`, `Packages/GameCore/Tests/EnforcementTests/**`.

## API
- `CameraEnforcer(tuning:mphToMps:road:run:)` throws `DataError`. `run` is `VanRunInfo` (mode, sections, `vanSeed`, `firstRun`, `firstRunCandidate`). `CameraEnforcer()` stays as an inert enforcer so the starter `Simulation` compiles until T-023 builds the real one.
- `activeVans: [CameraID]` is the van(s) picked for the run (GameWorld places the model from these).
- `updateTraffic(_:)` before each `step`: AI traffic for van line of sight (vehicles taller than 2.0 m block) and AI flashes. `trafficFlashes` lists fixed cameras that flashed AI traffic in the last step (not events, so the player's haptics never fire on them).
- Ticket `Penalty` carries `timePenaltySeconds` and `coinFine` of `ticketEffectByMode[world.mode]`. The simulation (T-026) applies them once; the first-run no-fine rule is the simulation's job.

## Rules
Tolerance `limit*(1+10%)+2 mph`, strict `>`. Fixed: front (centre + length/2) crosses `triggerLine` (half-open, counts once); only when the player's road is `enforcesRoad`; one ticket per pass; a pass resets when the camera is more than 300 m ahead again. Warning each tick within 300 m, beeps once at 300 and 150 m. Van: warns like a fixed camera, detects when route distance is within `detectionRangeMetres` before the van on the route carriageway with sight, one ticket per pass, `cameraPassedLegally` when the van is passed with no ticket. Placement: `SeededGenerator(vanSeed ^ placementSeedSalt)`, index `floor(unit * count)`; the `rng` given to `step` is never used.

## For the architect / producer
1. Contract has no van seed field: `VanRunInfo.vanSeed` is the parameter. `RunSetup`/`RunResult`/ghost need a `vanSeed` field so Time Trial can save it (D-P10).
2. `EnforcementModel.step` carries no AI traffic: use `updateTraffic` or add `traffic` to `step`.
3. Van route distance comes from `road.routePosition(of: camera.position)`; `triggerDistance` of a van is not used. T-020b van placement contract should keep van `position` on the verge, `type .mobileVan`.
4. No `r1s1.route.json` is in the repo yet, so tests use `StraightRoad` with the real level numbers (cam on `eastbound` road, vans at 930/2250/3450/4962 m). An r1s1 integration test (cam1/cam2 never flash the westbound player on the real route) belongs with T-023/T-032 once the file exists.
5. The "flash on first run: no fine" and Clean Licence flows are in the simulation.
