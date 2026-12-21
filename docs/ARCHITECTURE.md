# Architecture
owner: technical-architect · status: draft v1 (T-003, 2026-12-19), M2 contracts T-093 (2026-12-20), approval delegated to the producer under D-P01; the user can reopen any point.

Working title "Slip Away" is never used in identifiers. Bundle id, target, scheme and module names are neutral (`com.adarshanil.londondrive`, `LondonDrive`).

## 1. Targets

| Item | Choice |
|---|---|
| Minimum iOS | **iOS 26.0** (iPadOS 26.0). Covers iPhone 11 and later, so all iPhone 13+ target hardware. Gives `MeshInstancesComponent`, RealityView post-processing and the Declared Age Range API without availability forks (D-A01). |
| SDK / Xcode | iOS 27.3 SDK, Xcode 27.3 (27C47), Swift 6.4 toolchain. |
| Devices | Universal iPhone + iPad. iPhone is the target and **landscape only**; iPad gets the same game scaled, in all four orientations and any window size, without `UIRequiresFullScreen` (Apple TN3192). One window per app: `UIApplicationSupportsMultipleScenes` is false in `Config/App-Info.plist`, which holds only the Info.plist keys that have no build setting (D-A21). |
| Performance target | 60 fps on iPhone 13 (A15), 120 fps where ProMotion allows; no thermal throttling in a 15-minute session. |
| Language | Swift 6 language mode, strict concurrency `complete`, **warnings are errors** (Xcode targets via `Config/Shared.xcconfig`; every package target via `.treatAllWarnings(as: .error)`). |
| Gate simulator | `SIM="iPhone 17 Pro"` (iOS 26.1 runtime). Parallel tasks: `"iPhone 17"`, `"iPhone Air"` (also `"iPhone 17 Pro Max"`, `"iPhone 16e"`). The iOS 18.2 simulators (iPhone 16 family) cannot run an iOS 26 app. |
| Signing | `Config/Shared.xcconfig` leaves `DEVELOPMENT_TEAM` empty and optionally includes (`#include?`) the git-ignored `Config/Signing.local.xcconfig` (`*.local.xcconfig` in `.gitignore`), which sets `DEVELOPMENT_TEAM` from `secrets/apple-team-id.txt` for device and TestFlight builds; the one-line command that creates it is in `Shared.xcconfig`. Never committed (D-P12). The simulator gate passes with or without it. |

## 2. Modules

```
                 App (LondonDrive target: composition root only)
                  │
                GameUI ─────────────┐
               ╱   │               │
      GameWorld    │          GameServices
         │  ╲      │               │
         │ WorldAssets ◄───────────┤   (GameServices reads bundled sounds)
          ╲                        ╱
           GameCore package: GameCore ─► TrafficAI, PoliceAI, Enforcement, RoadNetwork ─► CoreContracts
tools/MapPipeline (Mac only) ─► CoreContracts        (arrows = "depends on"; no cycles)
```

| Module (SwiftPM target) | Single responsibility | Depends on | Owner | Paths |
|---|---|---|---|---|
| **CoreContracts** | Shared value types and protocols: ids, geometry conventions, seeded RNG, fixed step, input, run state, events, route-file schema, tuning loader, save schema, replay/ghost, feature flags, HUD snapshot | Foundation only | technical-architect only | `Packages/GameCore/Sources/CoreContracts/**` |
| **RoadNetwork** | Lane graph and spatial queries over loaded route sections; implements `RoadQuerying` | CoreContracts | gameplay-engineer | `Packages/GameCore/Sources/RoadNetwork/**` |
| **TrafficAI** | Traffic spawn, lane following, gaps, lane changes, signals (GDD 4.3); implements `TrafficModel` | CoreContracts | gameplay-engineer | `Packages/GameCore/Sources/TrafficAI/**` |
| **PoliceAI** | Pursuit, heat, tactics, roadblocks, LOS, escape, caught (GDD 4.7); implements `PoliceModel` | CoreContracts | gameplay-engineer | `Packages/GameCore/Sources/PoliceAI/**` |
| **Enforcement** | All camera types, tolerance, warnings, tickets (GDD 4.6); implements `EnforcementModel` | CoreContracts | gameplay-engineer | `Packages/GameCore/Sources/Enforcement/**` |
| **GameCore** | `Simulation` (headless entry point), vehicle dynamics, contact, driving rules, scoring, modes, economy, plausibility checks, GameCore tuning types | the five above | gameplay-engineer | `Packages/GameCore/Sources/GameCore/**` |
| **CoreTestSupport** | Test fakes (`StraightRoad`, `testTick`) shared by GameCore test targets; never linked into the app | CoreContracts | qa-engineer | `Packages/GameCore/Tests/CoreTestSupport/**` |
| **GameWorld** | RealityKit: route meshes from route files, entity sync from `RunState`, `RunSession` (frame loop), chase camera, effects | GameCore, WorldAssets | gameplay-engineer (contracts: architect) | `Packages/GameWorld/Sources/GameWorld/**` (`Contracts/` = architect) |
| **WorldAssets** | Bundled models, textures, audio + `manifest.json` (licence per asset) | none | art-audio | `Packages/WorldAssets/Sources/WorldAssets/Resources/**` |
| **GameServices** | Saves, StoreKit 2, Game Center, ads protocol, haptics/audio (feel), age assurance, wall clock | GameCore, WorldAssets (sound files) | platform-ui-engineer (contracts: architect) | `Packages/GameServices/Sources/GameServices/**` (`Contracts/` = architect) |
| **GameUI** | SwiftUI menus, HUD, touch controls, pause, results, settings, tutorial, `AppServices` wiring | GameCore, GameWorld, GameServices | platform-ui-engineer | `Packages/GameUI/Sources/GameUI/**` |
| **App** | `@main`, reads build flags, builds `AppServices`, shows `RootView`; privacy manifest | GameUI (+ products for imports) | platform-ui-engineer | `App/**` |
| **MapPipeline** | Offline OSM (+ optional TfL) → `data/routes/*.route.json` | CoreContracts | map-data task (gameplay-engineer); sanitiser files: architect | `tools/MapPipeline/**` |

Rules:
- `GameCore` (all six targets) imports Foundation only: no RealityKit, UIKit, SwiftUI, GameplayKit randomness, `Date()`, wall clocks or unseeded randomness. Reviewers reject any of these.
- `GameWorld` only renders state and turns touches into `PlayerInput` (via GameUI). Gameplay rules never live in RealityKit components or systems.
- `GameServices` hides every Apple service behind a protocol in `GameServices/Contracts`, so tests and previews use fakes.
- Traffic AI, police AI and enforcement are **separate targets that see only CoreContracts**. Each is unit-tested on `StraightRoad` with scripted player states. The `Simulation` orchestrates them through `TrafficModel`, `PoliceModel`, `EnforcementModel`.
- Manifests (`Package.swift`), `LondonDrive.xcodeproj`, `Config/*.xcconfig`, `.gate-scheme` and every `Contracts/` folder: technical-architect only.

### Project file policy
`LondonDrive.xcodeproj` is nearly empty: two targets (app, UI tests) whose sources are **folder-synchronized groups** (`App/`, `UITests/`), the five local packages as package folders, three xcconfig references and one folder reference (`data/tuning` → bundle `tuning/`). Adding, moving or deleting a Swift file, or adding a package test file, never edits the project file. New package test targets are pre-created so the shared scheme (`xcshareddata/xcschemes/LondonDrive.xcscheme`) rarely changes. Xcode 27.3 supports the JSON project format; conversion is deferred until the user opens the project in Xcode once (D-A03).

## 3. Contracts

Contracts are public, documented, `Sendable` value types and protocols. Engineers implement against them and never edit them.

**`Packages/GameCore/Sources/CoreContracts/`**
| File | Types | Purpose |
|---|---|---|
| Identifiers.swift | `RouteID`, `SectionID`, `CarID`, `CameraID`, `RoadID`, `JunctionID`, `SignalID`, `BuildingID`, `ShopSlotID`, `SpinOffID`, `VehicleID`, `LaneRef` | Typed ids from data files; `VehicleID` allocated deterministically |
| Geometry.swift | `Vec3`, `Vec2`, `GeoPoint`, `Pose`, `Plan` | World conventions: metres, Y up, -Z north, yaw 0 = north, right-hand |
| Random.swift | `SeededGenerator`, `RandomStream`, `FNV1a64` | xoshiro256** seeded by SplitMix64; per-subsystem streams; FNV-1a for daily picks |
| FixedStep.swift | `TickRate`, `FixedStepAccumulator` | 60 Hz fixed tick; frame-time accumulator with interpolation alpha |
| Input.swift | `PlayerInput`, `PlayerInput.HeldButtons` | Quantised steer/throttle/brake + edge buttons + held buttons (`.handbrake`, omitted from JSON when empty) (bit-exact replays) |
| DMath.swift | `DMath` | Deterministic sin/cos/tan/atan/atan2 from + - * / and sqrt; the only trigonometry allowed on simulation paths (section 5.1, D-A22) |
| Assists.swift | `DrivingAssists`, `DrivingAssists.Preset`, `AssistTuning` | Assist levels per run (steering, stability, traction, ABS, counter-steer); Settings presets casual/standard/pro = Full/Some/Off (T-122 C10); strengths per level are tuning |
| VehicleDynamics.swift | `VehicleDynamicsState` | Slip, yaw rate, load transfer, gear/rpm, surface per axle (and per wheel when the sides differ), drift flag, active assists, handbrake, vertical velocity, kerb strike; `VehicleState.dynamics` (nil for kinematic vehicles) |
| Surface.swift | `RoadSurfaceKind`, `SurfaceSample`, `BarrierKind`, `BarrierHit`, `SurfaceTuning` | What is under a wheel and where the hard edges are (section 5.3); grip/drag per surface is tuning |
| RouteDataV2.swift | `EdgeBand`, `BarrierPlacement`, `EdgeSide`, `EdgeProfile`, `JunctionSurface`, `StructureData`, `BarrierData`, `TerrainData` | Route format 2 additions, all optional (section 7.2) |
| RunSetup.swift | `GameMode`, `RunSetup`, `GameClock` | What defines a run (mode, sections, car, ranked, seed, vanSeed, in-game clock, assists; ranked runs use `effectiveAssists` = `.rankedDefault`). `vanSeed` is separate from the traffic seed (section 5.1); `RunResult.vanSeed` and `GhostTrack.vanSeed` read it from their `setup` |
| RunState.swift | `RunState`, `RunPhase`, `RunOutcome`, `VehicleState`, `VehicleKind`, `RouteProgress`, `CameraWarning`, `ScoreState`, `Penalty`, `Offence`, `SignalState`, `PursuitState`, `Prompts` | Observable state after each tick; `ScoreState.drift` = drift in progress (nil, omitted from JSON, when not drifting) |
| Events.swift | `GameEvent` (incl. `KerbStrike`, `DriftEnd`), `DriftScore`, `RunResult`, `Medal`, `RunStats` | What happened this tick; final result with Coins/XP computed by GameCore. `cameraPassed` = went past a camera or van whatever the outcome, no reward (D-A17). `kerbStrike` per wheel, `driftStarted`/`driftEnded(banked or lost)`, `Contact.barrierKind` beside `.barrier` (T-122 C8, D-A27) |
| Simulation.swift | `GameSimulation` | `step(input:dt:)`, `quit()`, `state`; the determinism contract |
| Subsystems.swift | `RoadQuerying` (incl. `surface(at:)`, `barrier(near:maxDistance:)`), `RoadLocation`, `LaneInfo`, `RoutePosition`, `ViewCone`, `WorldTick`, `TrafficModel`, `PoliceModel`, `EnforcementModel`, `VehicleIDAllocator` | Seams between the orchestrator and the separately tested AI modules |
| RouteData.swift | `RouteSectionData` and parts (`RoadData`, `LaneData`, `LimitSpan`, `JunctionData`, `LaneLink`, `RoutePathData`, `SignalData`, `CameraData`, `SignData`, `MarkingData`, `BuildingData`, `ShopSlotData`, `CoverZoneData`, `PropData`, `AreaData`, `Provenance`, `SourceRef`, `TflLayerData`) | Built route file schema (section 7) |
| DrivableEdges.swift | `StartTaper`, `DrivableEdges`, `EdgeLines`, `RoadData.drivableEdges(atDistance:)`, `RoadData.edgeLines(atDistance:)` | The one rule for a road's left and right drivable edge, including the taper after a lane drop and (format 2) paved bands; `EdgeLines` adds kerb, barrier and outer lines. Physics, pipeline and rendering all use it (D-A19, D-A23) |
| Tuning.swift | `TuningFile`, `DataSource`, `DataError`, `TuningLoader` | The one typed loader for `data/tuning` and route files |
| FeatureFlags.swift | `FeatureFlags` | `competitiveFeaturesEnabled` (section 10) |
| SaveGame.swift | `SaveGame` (v2, `migrationSteps`), `SectionBest`, `PlayerSettings`, `GraphicsQuality`, `SteeringPreset` | Save schema and migration steps (section 9) |
| Replay.swift | `SimulationVersion`, `InputLog`, `GhostTrack`, `Digest` | Replays, ghosts (both stamped with the simulation version that recorded them), deterministic state fingerprints |
| HUD.swift | `HUDSnapshot` | Small Equatable HUD view of `RunState`, including `nearestTrafficAheadMetres` / `nearestTrafficAhead` (tutorial step 3), `gear`, `rpmFraction` (needs `redlineRpm`), `driftScore` (T-122 C12) |

**`Packages/GameWorld/Sources/GameWorld/Contracts/`**: `RunSessionDriving` (the live run as GameUI sees it, including `restartError` and `setQuality(_:)`), `GameEventObserver`, `RenderSpace` (the only Double→Float / yaw(+pitch/roll)→quaternion conversion), `BodyAttitude` (visual pitch/roll from load transfer), `RenderQuality` (tier Low/High + overrides, `resolve(_:deviceTier:thermalDowngrade:reduceMotion:)`) (T-122 C11).

**`Packages/GameServices/Sources/GameServices/Contracts/`**: `SaveStore` + `SaveLoadResult`, `AdProvider` + `AdPlacement` + `AdOutcome`, `LeaderboardService`, `PurchaseService` + `StoreProduct` + `PurchaseOutcome` + `Grant`, `AgeAssuranceService` + `AgeSignals` + `AgeBand` + `ConsentOutcome`, `FeelPlaying` (`react`, `setHapticsEnabled`, `setReduceMotion`, `setEffectsVolume`, `warmUp`, `stopAll`), `WallClock`.

**Map pipeline sanitiser** (`tools/MapPipeline/Sources/MapPipelineCore/TagFilter.swift`, `Secrets.swift`, `Audit.swift`, `Projection.swift`): contract with docs/SECURITY.md rules 10-11b and R-13.

**Contract change process:** the engineer writes the needed change (type, field, reason) in their task report and tells the producer; the architect decides the same session, edits the contract, runs the gate and names the affected tasks. Additive changes (new optional field, new enum case with a default path) are preferred; renames and removals need every caller task listed.

## 4. Threading model (Swift 6 strict)

- **Main actor:** SwiftUI, RealityKit (`RealityView` content, entities, systems), `RunSession`, `AdProvider`, `FeelPlaying`, `AppServices`. The App target uses `SWIFT_DEFAULT_ACTOR_ISOLATION = MainActor`; packages annotate explicitly.
- **GameCore is value types, synchronous, nonisolated.** `Simulation.step` is a pure function of (state, input, dt) run on the main actor inside the frame callback: at 60 Hz with up to 40 traffic cars and 5 police it must stay under 2 ms on A15 (budget, section 12). If it ever needs to move off-main, it can, because everything is `Sendable`; that is a contract-free change.
- **Services** are actors (`SaveStore` implementations) or `Sendable` structs over Apple APIs; slow work (`load`, `save`, StoreKit, Game Center) is `async` and returns `Sendable` values.
- **Tasks have owners:** `RunSession` holds no detached tasks; the StoreKit `Transaction.updates` listener task is returned by `PurchaseService.startListening` and cancelled by its owner; SwiftUI uses `.task {}`.
- **Escape hatches** (`@unchecked Sendable`, `nonisolated(unsafe)`, `@preconcurrency`) need a comment proving safety and reviewer sign-off.

## 5. Frame and data flow

```
touch (GameUI controls) ──► PlayerInput (quantised) ──► RunSession.input
RealityKit SceneEvents.Update (per rendered frame, main actor):
  ticks = accumulator.advance(frameSeconds)          // 0...n, frame time clamped to 0.25 s
  repeat ticks: events += simulation.step(input, dt = 1/60); inputLog.append(input)
  if events not empty: observers.handle(events, hud) // feel (haptics/audio), tutorial, effects
  sync entities: interpolate(previousState, state, accumulator.alpha) → transforms
  hud = HUDSnapshot(state)                           // SwiftUI redraws only when it changes
end of run: RunResult → Economy (GameCore) → SaveGame → SaveStore.save (async)
```

### 5.1 Deterministic simulation
- Fixed tick `world.json: simulation.fixedTickHz` = **60 Hz** (confirmed). `dt` is always `TickRate.dt`; the simulation preconditions it.
- One `RunSetup.seed` per run (GDD 4.11). Each subsystem draws from its own `SeededGenerator.stream(.traffic | .trafficLaneChange | .signals | .police | .enforcement | .surprises | .cosmetic, seed:)`, so Time Trial traffic for a section's `trafficSeed` is identical in every mode and unaffected by police draws.
- **Van seed (D-P10, SECURITY rule 8):** mobile-van placement uses its own generator seeded with `RunSetup.vanSeed ^ enforcement.json: mobileVan.placementSeedSalt`, never `seed`. The caller that builds the `RunSetup` picks it (GameCore never draws system randomness): Time Trial = a fresh random `UInt64` at run start (never `trafficSeed`), Clean Licence = `seed` (the init default), first run = `firstRunCandidateId` (seed unused). Two Time Trial runs with different van seeds have identical traffic. `vanSeed` is encoded only when it differs from `seed` and decodes to `seed` when absent, so older saves and pinned digests stay valid.
- Banned in GameCore logic: `Date()`, system random, `Dictionary`/`Set` iteration order (sort or use arrays), floating-point results from RealityKit or physics. Collections in state are sorted by id.
- **Floating point:** `Double` throughout. Same binary + same inputs is bit-exact on one device. Across devices/OS versions, libm transcendentals are not guaranteed identical. **Rule (D-A22): no Foundation/libm `sin`, `cos`, `tan`, `atan`, `atan2`, `exp`, `log`, `pow`, `hypot` (or relatives) in CoreContracts, RoadNetwork, TrafficAI, PoliceAI, Enforcement or GameCore.** Use `CoreContracts.DMath` (built from + - * / and `squareRoot()`, which IEEE 754 defines exactly); for `exp`/`pow`-like curves use polynomials or rational fits in `DMath`-style code (ask the architect to add them to `DMath`). `DeterminismLintTests` (CoreContractsTests) scans those modules and fails the gate on any hit. GameWorld and GameUI may use libm (rendering only).
- **Verification:** `Digest.of(state)` (sorted-key JSON, FNV-1a) compares states; QA replays recorded `InputLog`s and checks the final digest. `Digest` fails closed: non-finite floats encode as `"nan"`/`"inf"`, any other encode failure traps (never a shared 0); a pinned digest test guards the encoding.
- **Headless entry point:** `try Simulation(setup:tuning:road:)` (seed = `setup.seed`; `road` = `RoadGraph` or a fake `RoadQuerying`) and `step(input:dt:)`. It throws `DataError` for data it cannot run (unknown car, bad countdown). The player's size comes from `cars.json`, the spawn pose from `RoadQuerying.startPose` (route data). Timers that decide outcomes (countdown, later penalties) count whole ticks, never accumulated seconds.
- **Decoding validates:** `TickRate` rejects `hz <= 0`; `PlayerInput` decodes through its clamping init and rejects unknown button and held-button bits, so a replay file cannot carry values the game would never produce.
- **Simulation version (C9):** `SimulationVersion.current` names the physics and rules this build runs (1 = M1 kinematic). `InputLog` and `GhostTrack` store the version that recorded them (absent in JSON = 1, written only when not 1, so M1 files and digests are unchanged). A log with another version is never re-simulated (`canResimulate`): replay tests skip it, leaderboard plausibility rejects it. Old ghosts still play back as poses and GameUI labels them "older physics". The architect bumps `current` when a GameCore change alters what any input sequence produces (T-095 lands the dynamic model with version 2).
- **Additive encoding rule:** every M2 field on a state, setup, input or log type is omitted from the JSON when it holds its old default (`dynamics` nil, `held` empty, `assists` `.standard`, `simulationVersion` 1), so pinned digests and stored files from M1 stay valid.

### 5.2 Ghosts and Game Center races (later)
- **Ghost (v1):** the best run stores a `GhostTrack` (poses at 10 Hz, ~6 KB per 3-minute run) plus its `InputLog` (~2 to 10 KB RLE). Playback interpolates poses: robust to small tuning changes. The input log backs leaderboard plausibility (re-simulate on device before submit; reject if the digest or minimum physical time fails, docs/SECURITY.md §6).
- **Drive Together (later):** host sends `RunSetup` (seed); everyone simulates traffic locally from the same seed, so traffic matches without streaming it. Each client is authoritative for its own car and sends 10 Hz pose/speed snapshots over `GKMatch`; remote cars are rendered as interpolated ghosts with soft push contact. Desync check: periodic `Digest` of traffic state; on mismatch, resync traffic from the host's snapshot. No server needed.

### 5.3 Vehicle physics
Still all in GameCore and deterministic. **No RealityKit physics** for rules (D-A05): RealityKit only draws what GameCore reports (pose, pitch/roll from load transfer, wheel spin, spin/bounce).

**M1 (shipping now, `SimulationVersion` 1):** kinematic bicycle model on a rail: speed along the heading, yaw rate clamped by a grip limit, constant accel/brake from `cars.json`, cars always upright. Walls are the lane edges (`RoadEdges`, `drivableEdges`), kerb lines from `RoadData.kerbs`. Contact is plan-view oriented boxes with scripted spin/wreck.

**M2 (T-094 spike, T-095 build, `SimulationVersion` 2): single-track dynamic model, arcade-realistic (D-A24).**
- State per dynamic car: body velocity (forward, lateral), yaw rate, front/rear slip angles, filtered longitudinal/lateral load transfer, driven-wheel slip, gear, rpm, surface per axle (`wheelSurfaces` when one side differs), drift flag, assists that fired this tick, handbrake, vertical velocity and kerb strike (new fields omitted from JSON while default). Published as `VehicleState.dynamics` (`VehicleDynamicsState`, nil for traffic, which stays kinematic but gets mass for contacts).
- Tyres: lateral force from slip angle with a peak-then-plateau curve (Pacejka-like shape from `DMath`, or piecewise linear), friction circle per axle coupling brake/throttle with cornering, load sensitivity. Powertrain: torque curve, auto gears, aerodynamic drag + rolling resistance, engine braking; top speed falls out of power vs drag (plus a safety clamp).
- **Assists (all tuning):** steering (limits steer near front-slip peak), stability (yaw-rate blend towards the driver's target), traction control, ABS, counter-steer, optional handbrake (`PlayerInput.held.handbrake`). The run's set is `RunSetup.effectiveAssists`; ranked runs always use `DrivingAssists.rankedDefault`. Strength per level is `AssistTuning` (key `assists` in `controls.json`).
- **Integration:** semi-implicit Euler, a fixed number of substeps per 60 Hz tick (default 4, i.e. 240 Hz; tuning, fixed per run, part of the data fingerprint). Below ~3 m/s blend to the kinematic model (tyre models are singular at rest; keeps reversing crisp). Only `DMath` maths (section 5.1).
- **Road contact:** `RoadQuerying.surface(at:)` per axle gives the surface kind (asphalt, line, hard shoulder, kerb, verge, gravel), height and normal; grip and drag per kind from `SurfaceTuning` (key `surfaces` in `world.json`). Crossing into `kerb` is a strike (vertical kick, `kerbStrike` event later). `RoadQuerying.barrier(near:maxDistance:)` gives real walls (barrier kind, face normal); raised junction islands answer as `BarrierKind.island` (kerb height), kerbs and painted islands are surfaces only (`.kerb`, `.line`). When `surface(at:)` is nil (format 1 roads, fakes) the M1 rule applies: outside the lanes is a wall.
- **Contacts:** OBB detection kept; impulse response with mass (`cars.json: massKg`), restitution and friction at the contact point, so off-centre hits yaw the car. Scrape/crash/wreck severity stays as the scoring layer on top.
- **Code layout:** `GameCore/Driving/Dynamics/` (`TyreModel`, `Powertrain`, `ChassisState`, `Assists`, `VehicleDynamics`: pure functions over value types). `PlayerDriver` keeps the rules and calls the dynamics step. New `CarsTuning.Car` fields (CoG height, weight split, tyre and torque curves, drag) are GameCore tuning, not contracts.
- **Tests:** skidpad lateral g within ±5% of tuning, step-steer overshoot, 0-60 time, braking distance, a drift held N s with assists on, per-vector determinism digests; a headless lap of r1s1 with a lane-following bot for the balancer.
- **Budget:** player dynamics ≤ 0.1 ms per tick on A15; whole `step` ≤ 2 ms (section 12).

## 6. Rendering (GameWorld)

- **World build (once per run, loading screen):** `RouteSectionData` → meshes generated on a background task as plain `Sendable` vertex arrays, turned into `MeshResource`/`LowLevelMesh` on the main actor. Roads: ribbon meshes along `centreline` with lane-line decals from `LaneData.rightLine`; markings from `MarkingData`; buildings: extruded footprints with procedural facade materials by `facade`; shop slots: unbranded fascia until a spin-off is approved; signs and props: instanced meshes keyed by `PropData.kind` (`MeshInstancesComponent`).
- **Chunking:** geometry grouped into ~250 m route chunks; chunks beyond the far plane or behind the camera are disabled. Target: ≤ 150 draw calls and ≤ 400k triangles visible.
- **Entities:** one `EntityRegistry` (`[VehicleID: Entity]`) updated from `vehicleSpawned/Despawned` events; traffic types share meshes/materials.
- **Interpolation:** transforms = `RenderSpace.interpolate(previous, current, alpha)` so 120 Hz displays stay smooth on a 60 Hz simulation; cars with dynamics use the `attitude:` overload with `BodyAttitude.from(dynamics, …)` (gains are GameWorld render tuning, T-109).
- **Quality:** `RenderQuality` from `PlayerSettings.graphicsQuality` + device tier + thermal (hysteresis in GameWorld) + Reduce Motion, applied with `RunSessionDriving.setQuality(_:)`; rendering only, never read by GameCore.
- **Camera:** one chase-camera controller (`view_camera.json`) with damping; Reduce Motion removes shake, blur and speed lines.
- **Effects:** speed lines and boost flash as lightweight entities/shaders; RealityView post-processing (bloom/motion blur) only if the frame budget allows, off with Reduce Motion.
- Assets come from `WorldAssets` (`Entity(named:in: WorldAssets.bundle)`) loaded async during loading; placeholders are generated primitives.

## 7. Data

### 7.1 Tuning
- Source of truth: `data/tuning/*.json` (game-designer). Bundled as the folder `tuning/` (folder reference in the app target), read with `TuningLoader(source: .directory(Bundle.main.resourceURL!.appending(path: "tuning")))`.
- Each module declares `TuningFile` structs for the files it reads; field names = JSON keys; `_`-prefixed keys ignored. A decode error names file and key path; QA has a test that every tuning file decodes.
- Tests, the playtest harness and replays read `<repo>/data/tuning` directly.

### 7.2 Route files
- `data/routes/<sectionId>.route.json` (generated by `tools/MapPipeline`, owned by the map-data task) and optional `data/routes/<sectionId>.tfl.<layer>.json`. Bundled as the folder `routes/` (folder reference in the app target, T-020b), read at `Bundle.main.resourceURL!.appending(path: "routes")`. Everything in `data/routes/` ships, so only built, audited route files go there.
- **Cameras:** level files call the van `type: mobileSpeed`; `CameraType(levelType:)` and `CameraType` decoding map it to `.mobileVan` (route files always write `mobileVan`). Van records carry `CameraData.placement` (`verge` | `sideRoadMouth`, from `mobileVanCandidates[].placement`); it is nil for every other camera and omitted from the JSON when nil.
- JSON, sorted keys, coordinates rounded to 1 cm: diffable and deterministic (same inputs = same bytes). Expected 1 to 3 MB per section; if a file passes 4 MB the pipeline also writes an LZFSE-compressed copy and the loader prefers it.
- **Lane drops:** `RoadData.startTaper` is extra surface at the start of a road with fewer lanes than the one before it; omitted from the JSON when nil. Never derive a road's edge by summing lanes: use `drivableEdges(atDistance:)`.
- **Format versions:** `RouteSectionData.currentFormatVersion` = **2**; loaders (`TuningLoader.loadRoute`, `RoadGraph`) accept `supportedFormatVersions` = **1...2** during M2 and reject anything else. Format 1 is dropped (a contract change) once every bundled route file is format 2.
- **Format 2 additions (T-093 C6, all optional; absent = unknown, never "none"):**
  - `RoadData.edges: EdgeProfile?`: per side, `edgeLine` + ordered `bands` outward from the outer lane edge (`hardShoulder`, `strip`, `kerb`, `verge`, `footway`, `gravel`; width, step height ≤ 0.5 m) + optional `barrier` (`BarrierKind`, offset from the lane edge, height). Defaults by road class come from `world.json` in the pipeline.
  - `RoadData.pairedRoad` + `reservationWidthMetres`: the other carriageway of a dual carriageway and the reservation width between them.
  - `JunctionData.surface: JunctionSurface?`: the junction's paved area as one polygon (CCW outline, y = surface height) with `islands` (raised = solid, painted = drivable) and a kerb height. Ribbons are trimmed to it so arms butt-join; nil = fall back to overlapping ribbons.
  - `RouteSectionData.structures` (`decks`, `piers`, `walls`, `portals`), `barriers` (free-standing barrier polylines), `terrain` (`TerrainData`: height grid, row-major, bilinear `height(atX:z:)`; nil = flat y 0).
  - `MarkingData.Kind` gains `chevrons` and `edgeLine`; readers ignore kinds they do not draw.
  - Every new collection is omitted from the JSON when empty and every new optional when nil, so a file without format 2 data encodes byte-identically (apart from `formatVersion`). Decoders validate (finite, non-negative widths, ≥ 3-point outlines, grid size matches) and refuse bad data with the key path.
- **Edge rule extended (C7, D-A23):** `RoadData.drivableEdges(atDistance:)` = lanes + start taper + paved bands (hard shoulder, strip) touching the lane edge. `RoadData.edgeLines(atDistance:)` adds the lane edges, the first kerb's inner face, the barrier face and the outer end of the bands. Without `edges` both give exactly the M1 result. Pipeline, `RoadNetwork` (`surface(at:)`, `barrier(near:)`) and GameWorld meshes all read these, never their own sums.
- **Adding a road or section is data only:** add the section to `data/levels`, run `map-pipeline fetch` and `build`, commit the output. No Swift changes.

## 8. Map pipeline (`tools/MapPipeline`, Mac only)

```
data/levels/<route>.json (bounds, start/finish, cameras, shop slots, trafficSeed)
        │
 fetch  │ Overpass query for the section bounds + 300 m margin ──► build/map-cache/<section>/osm.json (git-ignored)
        │ optional --tfl: TfL Bus Lanes / Traffic Signals / Yellow Boxes ──► build/map-cache/<section>/tfl-*.json
        ▼
 sanitise  TagFilter allow-list per element kind (drops name/brand/operator/website/phone/... on shops, amenities,
        │  service roads; keeps road ref and street names on public highways only)
        ▼
 build  project to local metres (LocalProjection, origin = section start) → carriageways and lanes
        │ (lanes, turn:lanes, bus:lanes, width or world.json defaults) → junction lane links → route path
        │ (start/finish from data/levels) → limits (maxspeed spans) → signals → cameras (data/levels records,
        │ osm/design origin kept) → side roads cut at the 200 m rule with blocks → buildings (height from
        │ height or levels x 3.2 m) → shop slots (spinOffId only) → cover zones (bridge/tunnel/layer>0 over route)
        │ format 2 (T-097): junction clusters (flood-fill roundabout/link ways from route nodes) → scenery roads to
        │ the view radius → carriageway pairing (same ref, antiparallel, < 40 m) → junction surfaces (union of arm
        │ edges, filleted, islands as holes; ribbons trimmed to it) → edge profiles (OSM shoulder/sidewalk/kerb/
        │ barrier, else class defaults) → structures (decks, piers, walls, portals; height overrides in data/levels)
        │ → parabolic vertical curves (≤ 6% on trunk) → markings (give-way, chevrons, arrows, hatching, edge lines)
        │ → terrain grid (10 m, flat unless meeting embankments/cuttings)
        ▼
 write  data/routes/<section>.route.json (+ <section>.tfl.<layer>.json, each its own file)
 audit  map-pipeline audit [--banned secrets/banned-names.txt] data/routes  → exit 1 on any real name, 2 if it cannot audit
```
- **Format 2 output (T-097):** the pipeline writes `formatVersion` 2 (the `RouteSectionData` init default) and fills the section 7.2 additions. Expect r1s1 to grow from 0.76 MB to ~2-3 MB; the 4 MB LZFSE rule still applies. The new fields carry geometry only (no names), so the allow-list and audit rules below are unchanged; `BarrierData`/`StructureData` have no free-text field.
- **Shop and brand names:** stripped by the allow-list (not a deny-list), and the schema has no name field for shops. QA also runs `audit` on the built `.app` (docs/SECURITY.md 11b).
- **Where the real names live (binding):** the banned real-name list and the real-to-spin-off mapping live **only** in the git-ignored `secrets/banned-names.txt` (UTF-8, one name per line, `#` comments, optional `Real Name => Spin-off Name`). Never in `docs/`, `data/`, code, tests, commit messages or CI output: the repo is public and such a list is evidence of intent (R-07). `audit` reads it by default from the repo root and prints hits as list entry numbers, not names. Tests use made-up names only.
- **Classification (binding):** `TagFilter.classify` decides each element's kind. Any way or relation with `shop`, `amenity`, `craft`, `office` or `tourism` is `.building` (if tagged `building`) or `.area`, never `.highway`, so a street-name rule can never keep a business name; nodes are `.node`, which keeps no `shop`/`name`/`brand`. `filter(.highway)` re-routes a POI to `.area` as a backstop.
- **Road-sign destinations (binding):** `destination`, `destination:ref` and `destination:lanes` are kept only when the builder passes the banned list: an entry naming a real store becomes its mapped spin-off name or is dropped (lane positions kept). Without the list they are dropped. The builder must load the list (and fail if it cannot) before writing any route file.
- **Audit fails closed (binding):** a missing, unreadable or empty list, no paths, a path that does not exist or cannot be read, or paths containing no files exit 2. Folders and `.app` bundles are scanned recursively (hidden files included); every file is read as bytes and matched as lossy UTF-8 and as UTF-16 (both byte orders). Matching is case-insensitive and whole-word (no letter or digit directly before or after, so names like "A&Z" work). **Limits:** it cannot catch near-spellings, spacing or punctuation variants, names in compressed data (`Assets.car`, LZFSE copies: audit the uncompressed sources), or names drawn in images, textures and models; security-compliance and art review cover those.
- **TfL key:** `TflKey.load()` reads Keychain generic password service `tfl-app-key` (or `TFL_APP_KEY`). Never printed, logged, cached or put in errors; every URL printed or saved goes through `Redact.url`. The app never calls TfL. TfL features stay in their own files, never merged into OSM features; deleting a file removes the layer (R-13).
- **Verification:** each section has a verification task (game-designer) that checks lanes, limits, camera facing, start/finish and side roads against OSM and sets `verified` in `data/levels`; the pipeline copies it to `Provenance.verified` and per-limit `verified`.
- **Attribution:** `Provenance.attributions` feeds the credits/About screen with each line exactly as docs/SECURITY.md rule 5 words it. For OSM that is `Provenance.osmAttribution`: "Map data © OpenStreetMap contributors (ODbL), openstreetmap.org/copyright" (the pipeline writes the constant, never its own copy); TfL lines likewise when a TfL file is present. The OSM extract date of every bundled route file is listed in `docs/CREDITS.md`.

## 9. Save format

- **Codable file**, not SwiftData (D-A06): `Application Support/Saves/save.json`, excluded from nothing (iCloud device backup is fine; no CloudKit sync in v1).
- Envelope: `{ "formatVersion": 1, "payload": <SaveGame JSON, sorted keys>, "mac": <base64 HMAC-SHA256(payload)> }`; HMAC key = 32 random bytes created on first launch, stored in the Keychain (`kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly`).
- Write: encode → write `save.json.tmp` → atomic replace; previous file kept as `save.backup.json`.
- Load: bad MAC or decode error → try backup → else per-field range checks (Coins 0...`economy.json` cap, owned cars must exist in `cars.json`, times above the physical minimum); out-of-range fields are reset individually and reported in `SaveLoadResult.repairedFields`; never punishes, never wipes everything.
- Migration: `SaveGame.version` + a chain of `migrate(vN → vN+1)` functions with a test per step. The steps are contract code (`SaveGame.migrationSteps`, JSON bytes in and out); GameServices' `SaveMigrator.standard` chains them. Current version 2 (T-122): v1 → v2 only bumps `version`; the v2 settings keys (`graphicsQuality`, `steeringPreset`, `assists`) are omitted at their defaults and decode to them when absent (D-A28). `SaveRepair` resets unknown `steeringPreset` values to `.standard`.
- **Enum rule (binding, D-A30):** adding a case to any enum stored in `SaveGame` (directly or nested: `GraphicsQuality`, `DrivingAssists.Level`, `GameMode`, `Medal`, ...) requires a save version bump with a migration step and test, because an older build cannot decode the new case. Settings fields added in v2 or later decode leniently (`(try? c.decodeIfPresent(...)) ?? default`), so an unknown value resets that one field and never makes the whole save unreadable; a test per field proves Coins and bests survive.
- Ghosts: `Saves/Ghosts/<section>-<mode>-<ranked>.ghost` (binary plist of `GhostTrack`).
- Coins/XP only change via GameCore `Economy` applied to a `RunResult`; GameServices stores, never computes.
- **Restores are not tampering (binding for the save task, security T-003 M4):** the HMAC key is `ThisDeviceOnly`, so every iCloud-backup or device-transfer restore fails the MAC. On a MAC failure with a decodable payload: keep every in-range value, reset only out-of-range fields, re-sign with this device's key and show no tamper message. Required test: a valid save loaded with a different key gives zero `repairedFields`. If the Keychain read fails (for example before first unlock, `errSecInteractionNotAllowed`), treat it as temporary: do not create a new key, do not overwrite or re-sign the save; load read-only and retry later.

## 10. Competitive feature switch (GDD 5.1, docs/SECURITY.md 4a)

- One build-time flag: `FeatureFlags.competitiveFeaturesEnabled`. Set by the compile condition `NINE_PLUS_BUILD` (absent = 13+, ships first) via `COMPETITIVE_CONDITION` in `Config/App.xcconfig`; read once in `App/LondonDriveApp.swift` (`BuildFlags.current`) and passed down in `AppServices`. No remote config, no server, no player setting.
- Off (9+): `LeaderboardService` is `DisabledLeaderboards` (no Game Center call at all), ranked toggle absent and every `RunSetup.ranked` false (`FeatureFlags.allowsRanked`), no Game Center challenges, no compete events, no share buttons, no friend ghosts, no forbidden words in player-facing strings. Behaviour per state is data in `modes.json: competitiveSwitch`.
- **Compile gate (D-A08):** all Game Center code lives in `App/Competitive/`, every file wrapped in `#if !NINE_PLUS_BUILD`; it is the only folder allowed to `import GameKit`. The 9+ build therefore contains no Game Center code and does not link GameKit. `BuildFlags.leaderboards()` picks the service, and `AppServices.slice` replaces any service with `DisabledLeaderboards` when the flag is off (second guard, unit-tested). The Game Center entitlement goes in a 13+-only entitlements file chosen by an xcconfig variable when the Game Center task adds it. QA checks `otool -L` on the 9+ binary shows no GameKit.
- QA builds and smoke-tests both: `scripts/gate.sh` (13+) and `xcodebuild ... COMPETITIVE_CONDITION=NINE_PLUS_BUILD` (9+), plus a unit test of `AppServices` in both states.
- Game Center ids: `lb.tt.<section>`, `lb.tt.<route>.full`, `lb.st.<route>`, `lb.cl.<section>`, `lb.weekly.featured` (docs/GROWTH.md 1.2). Achievement ids `ach.<name>`. Never the working title.

## 11. Platform services

- **Ads:** `AdProvider` protocol; the slice and default build use `NoAdsProvider`. An approved network (AdMob only after security-compliance re-checks R-01 at the pinned version: no tracking flag, no tracking domains) goes in a separate package `Packages/AdsAdapter` implementing `AdProvider`; removing it = delete the package and one line in the App composition root. Always non-personalised, child treatment, no IDFA, no ATT prompt, no `NSUserTrackingUsageDescription`.
- **Purchases:** StoreKit 2; product ids `com.adarshanil.londondrive.<name>` (MONETIZATION `<bundle>` = `com.adarshanil.londondrive`). Grant only on `.verified`; refunds per docs/SECURITY.md §6.
- **Age assurance (docs/SECURITY.md §4, R-05):**
  - `AgeAssuranceService` wraps the Declared Age Range API (available on our iOS 26.0 minimum; 26.2+ signals, including regulated-region detection, used when present via `#available`) and StoreKit `ageRatingCode`. Read-only: signals never relax child treatment.
  - PermissionKit's significant-change API is called before enabling any change listed in docs/SECURITY.md §5 for users the API says need consent; the feature stays off until approved.
  - **Fail closed (binding for the age task, security T-003 M5):** the shipping `AgeAssuranceService` returns an outcome that keeps the feature **off** whenever the PermissionKit API is unavailable (iOS 26.0/26.1), the call fails, or signals are unknown in a regulated region. `.notRequired` is returned only when the API positively says consent is not needed. (`UnknownAgeAssurance.notRequired` is acceptable only in the slice, which has no significant change.)
  - **Age band stays in memory (binding):** never write the age band or range to the save, `UserDefaults`, logs, analytics, Game Center or any file. Keep it in memory and re-query at launch and on every return to the foreground.
  - **Consent revocation without a server:** when a parent revokes consent, Apple stops the app from launching; the only signal Apple documents is the `RESCIND_CONSENT` App Store Server Notification, which needs a server. Our design makes that notification unnecessary to act on: no account, no server-side data, nothing to delete off-device. The app re-queries age signals at every launch and on returning to the foreground, and if consent for a significant change is no longer approved, turns that feature off again. We do not configure a server notification URL in v1. security-compliance to confirm this meets SB 2420 duties (R-05).
- **Game Center:** only constructed when `competitiveFeaturesEnabled`; authentication is lazy (first ranked run or leaderboard screen), never at launch.
- **Analytics:** none in the slice; v1 on-device counters only (`RunStats`).
- **Privacy manifest:** `App/PrivacyInfo.xcprivacy`: tracking false, no tracking domains, no collected data; required-reason APIs added by the task that uses them (for example UserDefaults CA92.1).

## 12. Budgets (iPhone 13, measured by QA on device before the slice is accepted)

| Budget | Target |
|---|---|
| Frame time | ≤ 16.6 ms at 60 fps; simulation step ≤ 2 ms; scene sync ≤ 2 ms |
| Memory | ≤ 700 MB resident during a run |
| Launch to first frame | ≤ 2 s cold; route load ≤ 3 s |
| App size | ≤ 300 MB download for v1 (slice ≤ 120 MB) |
| Visible triangles / draw calls | ≤ 400k / ≤ 150 |
| Textures | ≤ 2048² per atlas, ASTC; shared materials |
| Thermal | no "serious" thermal state in 15 minutes |

## 13. Third-party code

**None.** No SwiftPM remote dependencies, no SDKs, no CocoaPods/Carthage. Tools are Apple's (Xcode, SwiftPM) plus Python/zsh already on macOS. Each exception needs a reason, its privacy manifest, the pinned version and security-compliance approval, recorded in docs/DECISIONS.md. Only candidate so far: AdMob (blocked on R-01).

## 14. Tests and the gate

- One Swift Testing target per module (GameCore package: 7 incl. CoreTestSupportTests; GameWorld, GameServices, GameUI, WorldAssets: 1 each) plus the `LondonDriveUITests` XCUITest launch smoke test. All are in the shared `LondonDrive` scheme; `scripts/gate.sh` runs `swift test` on GameCore (Mac; bundles that read a clock run one test at a time, the rest in parallel, and both test counts must match the listing, D-A20) and then the scheme on the simulator (every bundle `parallelizable = NO`; keep it so, benchmarks run there too) with a result bundle (`build/gate.xcresult`). It prints passed/total per test bundle and fails if any `.testTarget` in `Packages/*/Package.swift` (or `LondonDriveUITests`) ran no tests, so a new test target must be added to the scheme in the same change. The scan strips `//` and `/* */` comments from the manifests first (string literals are kept, so a commented-out target is not required), then reads `.testTarget` `(` `name:` across whitespace and newlines; `name:` must be the first argument, and if any declaration yields no name the gate fails. `.testTarget(` written inside a string literal still counts (fails safe; don't do it). The UI test bundle names are the `<Name>UITests.xctest` products in `LondonDrive.xcodeproj` (today only `LondonDriveUITests`, the app target name plus `UITests`); a `UITests/` folder with no such product fails the gate. The gate fails closed: an unreadable result bundle, a summary script that crashes or exits non-zero, a summary without its end marker, or a result bundle that lists no bundles or zero tests is reported as targets that did not run, and PASS also requires a non-empty bundle list (D-A10, D-A16).
- Data-driven tests read `<repo>/data/...` via `#filePath`, which works on the Mac and in the simulator.
- `tools/MapPipeline` tests run with `swift test --package-path tools/MapPipeline` (Mac only, not in the gate; every change to the pipeline runs them).
- Every test has at least one `#expect` on real behaviour. Stubs get tests that pin what the stub does (no events, no ids taken, no random draws) until the feature task replaces them.
- Shared fakes and fixtures (`StraightRoad`, `Fixtures.minimalRouteJSON`, a hand-written route file) live in `CoreTestSupport` and have their own tests (`CoreTestSupportTests`).

## 15. Risks flagged to the producer

| Risk | Mitigation |
|---|---|
| Rendering 4.4 km of 1:1 London (roads, ~1,500 buildings, flyovers) at 60 fps on A15 | First world-rendering task starts with a perf spike on the r1s1 route file; chunking + instancing + procedural facades; budget table above. Contract change (e.g. LOD fields in `RouteSectionData`) decided within that task. |
| Charlie Brown's stacked flyovers: OSM `layer`/bridge data may not give exact deck heights | Pipeline uses `layer` × 6.5 m default clearance with per-way overrides in `data/levels`; verification task checks the approval view. |
| Cross-device float determinism | Own `DMath` for transcendentals; ghosts play poses; races sync snapshots, not lockstep. |
| Only iOS 26.1 and 18.2 simulator runtimes installed | Gate uses iPhone 17 Pro (26.1). Device testing on an iPhone 13 needs the user's signing team (with the user). |
| Declared Age Range returns nothing on the simulator | `UnknownAgeAssurance` fallback; child treatment is on regardless. |
