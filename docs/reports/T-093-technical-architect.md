# T-093 Contracts M2a + M2b (C1-C7, C9)
owner: technical-architect · 2026-12-20 · spec: docs/reports/T-092-technical-architect.md §4 · absorbs T-041 and T-096

All changes are additive. M1 behaviour, M1 files and pinned digests are unchanged: every new field is omitted
from the JSON at its old default (D-A25). Decisions: D-A22 (DMath), D-A23 (edge bands), D-A24 (driving model),
D-A25 (simulation version / encoding rule). ARCHITECTURE §3, §5.1, §5.3, §7.2, §8 updated.

## What changed
| # | Where | What |
|---|---|---|
| C1 | `CoreContracts/DMath.swift` (moved from `GameCore/Math`) | `DMath` is a contract. `GameCore/Math/DMath.swift` is now `public typealias DMath = CoreContracts.DMath` so files importing only GameCore still compile. Call sites switched: `RoadNetwork/RoadGraphBuilder.swift`, `TrafficAI/TrafficDirector+Spawning/+Joints/+LaneChange.swift`, `Enforcement/EnforcementGeometry.swift`, `CoreContracts/HUD.swift`. New `DeterminismLintTests` fails the gate on any libm transcendental in CoreContracts, RoadNetwork, TrafficAI, PoliceAI, Enforcement, GameCore. |
| C2 | `CoreContracts/VehicleDynamics.swift`, `RunState.swift` | `VehicleDynamicsState` (forward/lateral m/s, yaw rate, slip front/rear, load transfer long/lat, wheel spin, gear, rpm, surface per axle, `isDrifting`); `VehicleState.dynamics: VehicleDynamicsState?` (init default nil). |
| C3 | `Input.swift` | `PlayerInput.held: HeldButtons` (`.handbrake`); absent decodes as empty, unknown bits rejected, empty not encoded. |
| C4 | `Assists.swift`, `RunSetup.swift` | `DrivingAssists` (levels off/low/medium/high for steering, stability, traction, abs, counterSteer; `.standard`, `.rankedDefault` = `.standard`, `.off`); `RunSetup.assists` (init default `.standard`, not encoded when `.standard`), `RunSetup.effectiveAssists` (ranked → `.rankedDefault`). `AssistTuning` = strength per level. |
| C5 | `Surface.swift`, `Subsystems.swift` | `RoadSurfaceKind` (asphalt, line, hardShoulder, kerb, verge, gravel), `SurfaceSample` (kind, height, normal, road), `BarrierKind`, `BarrierHit`, `SurfaceTuning`. `RoadQuerying.surface(at:) -> SurfaceSample?` and `barrier(near:maxDistance:) -> BarrierHit?` with default implementations (asphalt on lanes only / no barriers), so `StraightRoad` and `RoadGraph` compile unchanged. |
| C6 | `RouteDataV2.swift`, `RouteData.swift` | Format 2: `RoadData.edges`/`pairedRoad`/`reservationWidthMetres`, `JunctionData.surface`, `RouteSectionData.structures`/`barriers`/`terrain`, `MarkingData.Kind.chevrons`/`.edgeLine`. `currentFormatVersion = 2`, `supportedFormatVersions = 1...2`; `TuningLoader.loadRoute` and `RoadGraphBuilder` accept both. Validating decoders (EdgeBand, BarrierPlacement, JunctionSurface, TerrainData, reservation width). |
| C7 | `DrivableEdges.swift` | `drivableEdges` = lanes + taper + paved bands (hard shoulder, strip) when `edges` exists, exactly M1 otherwise. New `EdgeLines` via `RoadData.edgeLines(atDistance:)`: lane, drivable, kerb, barrier, outer lines. |
| C9 | `Replay.swift` | `SimulationVersion` (`m1` = 1, `current` = 1); `InputLog.simulationVersion` + `canResimulate`, `GhostTrack.simulationVersion` + `isCurrentPhysics`; absent = 1, not encoded when 1. |

Not in this task (per T-092 §4): C8 (events), C10 (settings), C11 (render quality), C12 (HUD fields) land with their first consumer.

## Design choices that differ from the T-092 table
- `SurfaceSample` carries no grip factor: grip/drag per kind is `SurfaceTuning` (GameCore tuning) so RoadNetwork stays tuning-free and the designer balances surfaces in JSON (D-A23).
- `surface(at:)` returns an optional: nil = no edge data here, the caller keeps the M1 "outside lanes = wall" rule. Needed so format 1 roads and fakes behave as today.
- The contract surface enum is `RoadSurfaceKind`, not `SurfaceKind`: GameWorld already has an internal `SurfaceKind` (mesh material kinds).
- `SimulationVersion.current` stays 1. **T-095 must ask the architect to bump it to 2** in the same change that switches the player to the dynamic model.

## Existing tests touched (not weakened)
`CoreContractsTests/CoreContractsTests.swift`, two tests whose premise was "format 1 is the only version":
- `handWrittenRouteFileDecodes`: expected `formatVersion == currentFormatVersion`; the fixture is a v1 file, so it now expects `== 1` and that 1 is supported (stricter).
- `loaderRejectsOtherFormatVersions`: used 2 as the unknown version; now uses 3 and expects `supported: 2`. Same intent.
No other test changed. `DrivingMathTests` is unchanged and compiles through the GameCore typealias.

## New tests (CoreContractsTests, 24)
`M2ContractsTests.swift`: v2 sample through `TuningLoader.loadRoute` (every new field), v2 round trip, **real `data/routes/r1s1.route.json` (format 1) through the loader** with all v2 fields absent and drivable edges equal to M1, v1 encoding has no v2 keys, bad v2 data refused (7 cases), edge lines, held buttons, assists (encoding, ranked forcing, tuning tables), dynamics encoding, fallback `surface(at:)` on `StraightRoad`, `SurfaceTuning`, simulation version encoding/round trip. `DeterminismLintTests.swift`: the libm scan.

## Tuning keys for the game-designer (T-099) — all optional, defaults in code
- `controls.json` → `assists`: `{ "steering" | "stability" | "traction" | "abs" | "counterSteer": { "off" | "low" | "medium" | "high": 0...1 } }`. Defaults per table: off 0, low 0.3, medium 0.6, high 0.9 (`AssistTuning.defaultStrengths`). Unknown level names or values outside 0...1 are refused.
- `world.json` → `surfaces`: `{ "entries": { "<asphalt|line|hardShoulder|kerb|verge|gravel>": { "grip": x, "dragMps2": y } }, "kerbStrikeKickMps": 0.6 }`. Defaults: asphalt 1.0/0, line 0.95/0, hardShoulder 0.95/0.1, kerb 0.8/0.5, verge 0.55/2.5, gravel 0.45/4.0. Unknown kinds refused.
- Which preset is `.standard` / ranked (currently steering medium, stability medium, traction medium, ABS high, counter-steer medium) is a contract value; the designer can ask to change it before T-095 records any ranked run (changing it later changes ranked setup encodings).
- GameCore wiring (T-095): add `assists: AssistTuning?` / `surfaces: SurfaceTuning?` to the GameCore tuning structs that read `controls.json` / `world.json`, defaulting to `AssistTuning()` / `SurfaceTuning()`.

## Notes for downstream tasks
- **T-094/T-095 (driving):** write `VehicleState.dynamics` for the player only; read `setup.effectiveAssists`, `input.held`, `road.surface(at:)`, `road.barrier(near:maxDistance:)`; any new maths goes in `DMath` (ask the architect) — the lint test will fail on `exp`/`pow`.
- **T-097 (pipeline):** the pipeline now writes `formatVersion: 2` by default (it is the init default) even before it fills v2 fields; that is valid. Pipeline tests pass unchanged (59/59).
- **T-098 (RoadNetwork):** override the default `surface(at:)`/`barrier(near:)` in `RoadGraph`; use `edgeLines(atDistance:)` and `EdgeSide.band(atOffset:)`.
- **T-100 (meshes):** read `JunctionSurface`, `EdgeProfile`, `StructureData`, `TerrainData`; `MarkingData.Kind` has two new cases (no exhaustive switches exist today).
- `TflLayerData` still defaults its `formatVersion` to `RouteSectionData.currentFormatVersion` (now 2); nothing checks it today.
- Timing benchmarks (`TrafficDeterminismTests`, `TrafficFollowUpTests` "< 0.5 ms") were over budget during this session with libm and with DMath alike under machine load average 36-74 (other agents building); not caused by this change. See gate result in the handoff.

## Gate (`SIM="iPhone 17 Pro" scripts/gate.sh`, 3 attempts): FAIL, UI tests only, under heavy machine load
Machine load average 12-74 throughout (other agents building in parallel). Every unit bundle passed on attempt 3,
and the failing UI test changed on every run:
| Attempt | GameCore (swift test) | Xcode bundles | Failures |
|---|---|---|---|
| 1 | 358/358 except traffic benchmark | all unit bundles pass; UITests 2/16 | traffic `< 0.5 ms` benchmark; Credits x2, LaunchSmoke, Pause, SliceFlow (timeouts 100-350 s) |
| 2 | benchmark fail again | did not run (GameCore stage failed) | traffic benchmark; Credits splash, Pause |
| targeted rerun (Credits, Pause, LaunchSmoke only) | - | - | Credits splash and Pause **passed**; Credits About and LaunchSmoke timed out |
| 3 | **pass** (118/118 timed serial, 240/240 parallel) | CoreContracts 56/56, Enforcement 36/36, GameCore 142/143 (1 known issue, pre-existing), GameServices 47/47, GameUI 89/89, GameWorld 77/77, PoliceAI 1/1, RoadNetwork 48/48, TrafficAI 70/70, WorldAssets 5/5; UITests 6/16 | `SliceFlowTests:50`: after the DEBUG autopilot **finished r1s1** ("Finished" shown), the menu did not appear within 20 s of tapping Next |
Why I think this change is not the cause: none of the failing UI paths decode anything this change touched in a way
that can fail (credits use the `Provenance.osmAttribution` constant; the route loads, because the run starts and the
autopilot finishes); the traffic benchmark also failed with the libm version (A/B measured in this session: 0.61/0.87 ms
with libm vs 0.58/0.71 ms with DMath, both over 0.5 ms under load), and passed on attempt 3. Recommendation: build-runner
re-runs the gate on a quiet machine before merge. Map pipeline: 59/59 tests pass against the new contracts.

## Fix round 1 (code review shoulds)
- Determinism lint (`DeterminismLintTests`): strips `//`, nested `/* */` comments and string contents first; catches
  module-qualified calls (`Foundation.`, `Darwin.`, `Glibc.`, `CoreFoundation.`, `simd.`), float forms (`sinf`), and
  adds `asinh/acosh/atanh/fmod/remainder/erf/erfc/tgamma/lgamma`. Self-test `lintCatchesQualifiedFloatAndHiddenCalls`.
- `RunSetup.encode` writes `effectiveAssists`: a ranked setup with `assists` mutated to `.off` encodes and digests
  like an untouched one (test `mutatedRankedSetupEncodesAsUntouched`).
- `RoadQuerying.barrier(near:)` doc: raised junction islands answer as new `BarrierKind.island` (height = junction kerb
  height; GameCore decides wall vs mount); junction outline kerbs and edge kerb bands are never barriers, they answer
  `surface(at:) == .kerb`; painted islands answer `.line`.
- `VehicleDynamicsState` (additive, each omitted while default, old JSON decodes): `assistsActive: ActiveAssists`
  (abs, traction, stability, steering, counterSteer), `handbrakeEngaged`, `verticalMps`, `kerbStrike`,
  `wheelSurfaces: WheelSurfaces?` (per wheel; nil = both wheels on the axle surface; when set the axle fields hold
  the lower-grip wheel). Tests `VehicleDynamicsAdditionsTests`.
- Checks (no full gate, by instruction): `swift build --build-tests` clean; `swift test --filter CoreContractsTests`
  60/60 incl. lint; pinned M1 digests (`pinnedDigest`, `DrivingMathTests`) unchanged. The traffic `< 0.5 ms` benchmark
  failed again under load (untouched code, same as attempts 1-2 above).
