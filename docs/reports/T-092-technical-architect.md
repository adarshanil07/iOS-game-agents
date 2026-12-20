# T-092 Technical audit for Milestones 2 and 3
owner: technical-architect · 2026-12-20 · input: D-P18 (arcade-realistic, M2 = roads + driving + depth, M3 = graphics)
No code changed. Contract edits listed in section 4 are made by the architect in the first M2 task (T-093), not here.

## 1. Driving model

### What it is today (`GameCore/Driving/PlayerDynamics.swift`, `PlayerDriver.swift`, `CarStats.swift`)
- **Kinematic bicycle model on a rail.** State is `pose` + scalar `speedMps` + `steerAngle`. Velocity is always along the
  heading: the car cannot slide, so there is no slip angle, no drift, no understeer/oversteer, no weight.
- Yaw rate = `v·tan(δ)/L`, clamped to `gripG·g/v`. Hitting the clamp just widens the turn on rails ("ice-free
  understeer"); grip is the same at any throttle/brake, so trail-braking, lift-off and power-oversteer do not exist.
- Longitudinal: constant `accelMps2` up to `topSpeedMps` (no gears, no torque curve, no drag curve, no engine braking
  model beyond a flat `coastDecelMps2`). Braking is constant decel; no ABS/lock-up.
- `massKg` is in `cars.json` but unused. Wheelbase = car length. No suspension, so no pitch/roll for the renderer.
- **Walls are the lane area.** `RoadEdges.offRoadPoint` treats anything outside lane surfaces (+0.5 m slack) as a wall;
  the car slides along it with its velocity projected. No verge, hard shoulder, kerb strike, or real barrier line.
- Contact: plan-view OBB push-out, severity by relative speed, then scripted spin/wreck. No impulse, no yaw from an
  off-centre hit, so crashes look canned.
- Surface height = nearest lane pose `y` (no slope pitch, no crest unload).
- Good and worth keeping: 60 Hz fixed step, quantised `PlayerInput`, `DMath` (bit-exact trig), digest replays, the
  separation of driver (rules) from dynamics (numbers), and the wreck/respawn/wrong-way rules.

### Recommended model (arcade-realistic, still deterministic)
A **single-track (bicycle) dynamic model with a simple tyre curve and load transfer**, not a 4-wheel rigid body.
It gives slip, drift and weight with ~40 flops per substep and stays tunable by a designer.
- State per player car: body velocity `(vx, vy)` in car frame, yaw rate `r`, front/rear slip angles, longitudinal and
  lateral load transfer (filtered), wheel spin ratio, gear/rpm, surface under each axle.
- Tyres: front and rear lateral force `Fy = D·sin(C·atan(B·α))`-style curve built from `DMath` (or a cheaper
  piecewise-linear "peak then plateau" curve; designer picks). Friction circle per axle couples brake/throttle with
  cornering: braking in a turn loads the front (turn-in), lifting/power on a RWD car steps the rear out (drift).
- Load transfer: `ΔFz_long = m·ax·h/L`, `ΔFz_lat` per axle, low-pass filtered (gives the "weight" feel and the
  pitch/roll the renderer shows). Tyre peak force scales sub-linearly with load (load sensitivity) for stability.
- Powertrain: torque curve (5 points), gears with auto-shift, drag `½ρCdA v²` + rolling resistance, engine braking.
  Top speed falls out of power vs drag instead of a hard clamp (keep a hard safety clamp).
- **Arcade assists (the "forgiving" half, all data):** steering assist that reduces steer as front slip nears peak;
  stability assist (yaw-rate target blend: `r ← r + k·(r_target − r)`, k from tuning, 0 = sim); counter-steer assist
  during drifts; traction control; ABS; optional handbrake that drops rear grip for a set factor. Ranked runs force
  one fixed assist set (fairness), set in `RunSetup`.
- Integration: semi-implicit Euler at **4 substeps per 60 Hz tick (240 Hz)** inside `step`; substep count is tuning
  but fixed per run and part of the data fingerprint. Low-speed blend to the kinematic model below ~3 m/s (tyre
  models are singular at v→0; this also keeps parking/reversing crisp).
- Collision: keep OBB detection, add an impulse response (mass from `cars.json`, restitution, friction) with the
  contact point, so hits produce yaw. Severity rules (scrape/crash/wreck) stay as the scoring layer on top.
- Road contact: query the new surface API (section 4, C5): asphalt / kerb (strike + small vertical kick) / verge
  (low grip, drag) / barrier line (real wall with normal). Slope pitch from centreline `y` along heading.
- Structure: `GameCore/Driving/Dynamics/` (`TyreModel`, `Powertrain`, `ChassisState`, `Assists`, `VehicleDynamics`
  = pure functions over value types). `PlayerDriver` keeps the rules and calls `VehicleDynamics.step`. Traffic keeps
  its kinematic lane follower (cheap) but gets mass for contact. Police can use the same dynamics later.
- Determinism: only `DMath` trig, no `pow`/`exp` from libm (use polynomial or table-free rational fits), all state
  in `Double`, fixed substep. Tests: skidpad (steady-state lateral g within ±5% of tuning), step-steer yaw overshoot,
  0-60 time, braking distance, drift can be held for N s with assists on, determinism digest per test vector.
- Playtest harness: add scripted manoeuvre runs (`SimHarness` lap of r1s1 with a lane-following bot) so the
  balancer can tune `cars.json` headless.
- Perf budget: player dynamics ≤ 0.1 ms per tick on A15; whole `step` stays ≤ 2 ms (section 12 of ARCHITECTURE).
- **Risk:** feel on a touch screen. Prototype first (T-094 spike, throwaway branch) with three steering/assist
  presets and a debug HUD (slip angles, g), on device, before the designer locks tuning keys.

## 2. Road geometry

### Why Charlie Brown's Roundabout renders as fragmented strips (screen `docs/reports/screens/T-043-charlie-browns.png`)
1. **Most of the ring is missing from the data.** `RouteBuilder` step 2 keeps a `junction=roundabout` way only if one
   of its nodes is within 60 m of a *route* road. At Charlie Brown's the A406 flies over a large ring, so only 3
   ring ways (`jr228970284`, `jr228970283`, `jr2863605`, 33-64 m each) qualify; the rest of the ring never reaches the
   route file. r1s1 has 11 "roundabout" junction records but most have a single link.
2. **Side roads stop dead.** Side roads are cut at the 200 m rule (or at the next junction, 30-50 m here) plus 60 m
   `sceneryBeyondBlockMetres`, and nothing beyond is emitted: the file has **zero `scenery` roads**, so every arm ends
   in a squared-off slab in a field.
3. **Junctions are overlapping ribbons, not surfaces.** Each `RoadData` is one ribbon (`RoadRibbon`) mitred only to
   its own chain. Where arms meet, ribbons overlap at angles or leave wedges; `JunctionClipper` hides kerbs and lines
   that fall on another ribbon but adds no fill, so mouths show notches, triangles of grass and z-stepped slabs.
4. **One-way carriageways are independent.** There is no link between `route` and `opposing` roads, so the central
   reservation is just grass of whatever width OSM centrelines imply; no barrier, no verge, no hard shoulder.
5. **Heights are coarse.** Bridge/tunnel `y` comes from `layer` × design height with linear ramps (max grade 0.08)
   and `HeightSmoother` only lowers ends; vertical curves have kinks; ground is flat at y=0 everywhere.
6. **No markings data:** `markings` is empty (no give-way lines, arrows, chevrons, hatching), lanes have widths but
   no edge lines, and road ends are not trimmed to stop lines.

### Pipeline changes (tools/MapPipeline)
- **Selection:** take whole junction clusters, not ways near the route: flood-fill `junction=roundabout` and
  `highway=*_link` from every route/opposing node out to the cluster boundary (graph, not distance). Emit roads
  beyond side-road blocks as `role: scenery` out to a view radius (e.g. 400 m), and minor streets in the visible
  band as scenery so the city has a street grid.
- **Carriageway pairing:** match `route`/`opposing` pairs (same `ref`, antiparallel, <40 m apart) and write the pair
  id and reservation width; the reservation gets a barrier type (from OSM `barrier=*` / defaults by road class).
- **Junction surfaces ("node polygons"):** for each junction cluster compute the union outline of the incoming
  carriageways' edges trimmed back to where they diverge, fillet the corners with kerb radius (default 6-10 m by
  class), and write it as a polygon with holes (central islands, splitter islands). Road ribbons are trimmed to the
  polygon boundary so they butt-join it. This is the standard OSM-to-mesh approach and fixes 1-3 at once.
- **Edge profile per road side:** lanes → edge line → hard shoulder/strip (OSM `shoulder`, default by class) →
  kerb or no kerb → verge width → barrier (steel, concrete step, parapet on structures, none) → footway. Written as
  ordered bands so rendering and physics read the same widths (extends the D-A19 single-rule idea).
- **Structures:** emit decks (outline, top height, thickness), piers (from deck length/spacing), abutments and
  retaining walls (cuttings for underpasses) as data, not guessed by GameWorld. Per-way height overrides in
  `data/levels` for the Charlie Brown's stack (6.5 m / 13 m layers, designer-verified) and for Crooked Billet.
- **Vertical alignment:** fit smooth parabolic vertical curves to ramps (no kinks), keep max grade ≤ 6% on trunk.
- **Markings:** generate give-way/stop lines at junction polygon entries, chevrons at merges/diverges, arrows from
  `turn:lanes`, hatching at gores, edge lines; keep `MarkingData` as polylines/polygons in road-local space.
- **Terrain (cheap):** a height field on a 10 m grid, flat by default, raised/lowered only to meet embankments and
  cuttings, so verges slope down from flyovers instead of floating.
- File size: expect r1s1 to grow from 0.76 MB to ~2-3 MB; the 4 MB LZFSE rule in ARCHITECTURE 7.2 still applies.
- `formatVersion` → 2. Loader accepts 1 (legacy, no new fields) during M2 only.

### Mesh changes (GameWorld/Geometry)
- `JunctionMesher`: triangulate junction polygons with holes (ear clipping, deterministic) with one UV frame;
  delete most of `JunctionClipper` once polygons exist (keep it for overlaps the pipeline misses).
- `RoadRibbon` becomes cross-section driven: sweep the edge-profile bands (asphalt, lines as separate thin strips or
  a decal pass, kerb with a 12 cm face and bevel, verge, barrier geometry) along the centreline with arc-length UVs
  (so textures do not stretch on bends). Barriers are swept profiles (W-beam, concrete step) or instanced posts.
- Structures: decks with thickness and parapets, instanced piers, retaining walls; tunnels with portals.
- Ground: terrain grid per tile with cut-outs for road surfaces (replaces quad-tree flat ground; resolves T-078).

## 3. Rendering architecture for M3 (RealityKit, iOS 26 minimum)
Confirm each API name in Apple docs (Xcode MCP DocumentationSearch) at task start; names below are the ones I expect.
- **Materials:** `PhysicallyBasedMaterial` with ASTC base colour + normal + ORM (occlusion/roughness/metallic) packed
  textures, 1-2 shared materials per surface kind (asphalt, worn asphalt, concrete, kerb, grass, brick, glass, metal).
  Road wear/variation from a second UV set or vertex colour, not unique textures. `CustomMaterial` (Metal surface
  shader) only for road markings with wear and wet roads if the budget allows. Building facades: a small
  texture-array/atlas set (London stock brick, render, shopfront glass, 1930s semi) chosen by `BuildingData.facade`.
- **Lighting:** one `DirectionalLight` sun with `DirectionalLightComponent.Shadow` (shadow distance ~120 m around
  the camera, tuned); `ImageBasedLightComponent` + `ImageBasedLightReceiverComponent` with an `EnvironmentResource`
  sky per time-of-day (`GameClock`), on the world root so all entities receive it. `GroundingShadowComponent` on cars
  as a cheap contact shadow. Baked ambient occlusion in vertex colour for buildings and under flyovers.
- **Sky and atmosphere:** sky dome mesh with gradient + clouds texture; distance fog by blending colour in the
  material (or post-process) to hide the far plane and give London haze.
- **Batching:** keep 400 m tiles and one mesh part per (tile, material). Repeated objects (lamp posts, barrier posts,
  sign gantries, trees, bollards, piers, street furniture) via `MeshInstancesComponent` keyed by asset. Vehicles:
  merge to ≤ 2 materials per model (T-027 already started), share `MeshResource`s across clones.
- **LOD (own system, RealityKit has none):** per tile three levels built at load: L0 full (< 250 m), L1 simplified
  (no kerb faces, barrier as quad strip, buildings without facade detail, < 600 m), L2 impostor-ish blocks (< far).
  Switch by `isEnabled` on tile children with hysteresis. Vehicles: LOD by distance (full / box-ish proxy).
- **Streaming along the route:** build geometry for all tiles off-main at load (pure Swift, already done) but only
  create `MeshResource`s for tiles within ~800 m of the route position; create ahead/release behind on a budget of
  ≤ 1 tile per frame (`LowLevelMesh` for in-place vertex upload). This bounds memory for 5 km sections and future
  multi-section routes, and is the natural place to fix T-080 (release on run end).
- **Post-processing:** RealityView post-processing (iOS 26) for tone mapping, bloom and light vignette only on
  "High"; off on "Low" and with Reduce Motion for motion blur. Measure before keeping.
- **Quality tiers:** `Low` (A15 / iPhone 13 baseline), `High` (A17 Pro and later). Chosen by device, overridable in
  Settings. Thermal state drops a tier (no-flicker hysteresis).
- **Perf budgets (iPhone 13, 60 fps):** frame ≤ 16.6 ms; sim ≤ 2 ms; scene sync + streaming ≤ 2 ms; draw calls
  ≤ 150 (Low) / ≤ 220 (High); visible triangles ≤ 400k (Low) / ≤ 800k (High); shadow casters only L0 within shadow
  distance; textures ≤ 2048² per atlas, ASTC, total texture memory ≤ 250 MB; resident memory ≤ 700 MB; app download
  ≤ 300 MB. Shader warm-up during the loading screen (render every material once off-screen) to remove first-run hitches.
- **Measurement:** device-only numbers count (simulator numbers in T-027 are not representative). Add a DEBUG perf
  overlay readout and a scripted fly-through (`-worldDrive YES`) used by QA on an iPhone 13 class device each M3 task.

## 4. Contract changes (architect edits, all additive unless noted)
| # | File | Change | Why / who reads it |
|---|---|---|---|
| C1 | CoreContracts (T-041) | Move `DMath` to CoreContracts; rule "no Foundation trig/libm on simulation paths"; switch RoadGraphBuilder, TrafficDirector, EnforcementGeometry, HUD.swift call sites | Cross-device determinism; the new model adds much more trig. **Blocking.** |
| C2 | RunState.swift | `VehicleState.dynamics: VehicleDynamicsState?` (body velocity, yaw rate, slip front/rear, load transfer long/lat, wheel spin, gear, rpm, surface per axle, `isDrifting`). Optional, omitted from JSON when nil, so traffic digests do not change | Physics state, render pitch/roll, tyre smoke, skid audio, HUD |
| C3 | Input.swift | `PlayerInput.held: HeldButtons` with `.handbrake` (decodes absent as empty; unknown bits rejected) | Drift/handbrake (designer decides if it ships) |
| C4 | RunSetup.swift | `RunSetup.assists: DrivingAssists` (steering, stability, traction, ABS, counter-steer levels); ranked forces `.rankedDefault` | Forgiving vs skilled; fair ranked |
| C5 | Subsystems.swift | `RoadQuerying.surface(at:) -> SurfaceSample` (kind: asphalt/line/kerb/verge/hardShoulder/gravel, grip factor, height, normal) and `barrier(near:maxDistance:) -> BarrierHit?`; default impls keep `StraightRoad` compiling | Physics reads real edges instead of "outside lanes = wall" |
| C6 | RouteData.swift (formatVersion 2) | `RoadData.edges: EdgeProfile?` (left/right bands: shoulder, kerb, verge, barrier kind, widths), `pairedRoad: RoadID?`, `reservationWidthMetres`; `JunctionData.surface: JunctionSurface?` (outline + holes); new `StructureData` (decks, piers, walls, portals); `BarrierData` polylines; `MarkingData.Kind` + `chevrons`, `edgeLine`; optional `TerrainData` grid; `RoadRole.scenery` already exists | Proper junctions, reservation, kerbs, barriers, flyovers |
| C7 | DrivableEdges.swift | Extend the one rule to edge bands (`drivableEdges` = lanes + shoulder; `kerbLine`, `barrierLine` offsets) | Same widths in pipeline, physics, render (D-A19) |
| C8 | Events.swift | `GameEvent.kerbStrike`, `.driftStarted/.driftEnded(score data)`, `Contact.Other.barrier(kind)`; continuous slip stays in state | Feel, scoring of drifts/near misses |
| C9 | Replay.swift | `simulationVersion: Int` in `InputLog` and `GhostTrack`; mismatched replays refuse to re-simulate, old ghosts shown as "older physics" and not used for plausibility | M1 inputs will not replay on M2 physics |
| C10 | SaveGame.swift | `PlayerSettings.graphicsQuality`, `steeringPreset`, `assists`; migration v→v+1 with test | Settings |
| C11 | GameWorld/Contracts | `RenderQuality` (tier + overrides) and `RunSessionDriving.setQuality(_:)`; `RenderSpace` gains pitch/roll from `VehicleDynamicsState` | GameUI settings → renderer |
| C12 | HUD.swift | `HUDSnapshot.gear`, `rpmFraction`, `driftScore?` (optional) | HUD |
Process: C1-C5, C9 in T-093 (one gate, one review); C6-C7 in T-096; C8, C10-C12 with their first consumer task.
New `CarsTuning.Car` fields (CoG height, weight split, tyre/torque curves, drag) are GameCore-owned, not contracts.

## 5. Task breakdown (IDs are proposals; producer numbers them)
Blocking first: **T-093 → T-094 → T-095** for driving; **T-096 → T-097 → T-098** for roads. Art research runs in parallel.
| ID | Task | Owner | Paths (non-overlapping) | Depends |
|---|---|---|---|---|
| T-093 | Contracts M2a: C1-C5, C9; DMath move + call-site switch; ARCHITECTURE 5.3 rewrite; DECISIONS | technical-architect | `Packages/GameCore/Sources/CoreContracts/**`, the 4 call-site files listed in C1, `docs/ARCHITECTURE.md`, `docs/DECISIONS.md` | - (blocking) |
| T-094 | Driving spike on throwaway branch: dynamic bicycle + assists + debug HUD, on device; report feel options | gameplay-engineer A | branch only; report `docs/reports/T-094-*.md` | T-093 |
| T-095 | Vehicle dynamics for real: `Driving/Dynamics/**`, PlayerDriver integration, impulse contacts, surface/barrier use | gameplay-engineer A | `Packages/GameCore/Sources/GameCore/Driving/**`, `.../GameCore/Tuning/CoreTuning.swift`, `Packages/GameCore/Tests/GameCoreTests/Driving*` | T-094, T-099 keys |
| T-099 | Handling tuning keys + values per car (cars.json, controls.json assists, steering presets) | game-designer | `data/tuning/cars.json`, `data/tuning/controls.json` | T-094 |
| T-096 | Contracts M2b: C6-C7 (route formatVersion 2, loader accepts v1 in M2) | technical-architect | `CoreContracts/RouteData.swift`, `DrivableEdges.swift`, `Tuning.swift`, `docs/ARCHITECTURE.md` §7-8 | T-093 (blocking for roads) |
| T-097 | Map pipeline v2: cluster selection, scenery roads, pairing, junction polygons, edge profiles, structures, vertical curves, markings, terrain; rebuild + audit r1s1 | gameplay-engineer B (map-data) | `tools/MapPipeline/**` (not sanitiser files), `data/routes/**`, `data/levels/*` height overrides via designer | T-096 |
| T-098 | RoadNetwork v2: read edges/junction surfaces; implement `surface(at:)`, `barrier(near:)`; graph through junction polygons | gameplay-engineer B | `Packages/GameCore/Sources/RoadNetwork/**`, its tests | T-096, T-097 data |
| T-100 | Road mesher v2: junction triangulation, cross-section sweep, barriers, kerbs, structures, terrain (closes T-076/T-078) | gameplay-engineer C | `Packages/GameWorld/Sources/GameWorld/Geometry/**`, GameWorld Geometry tests | T-097 |
| T-101 | Traffic on v2 roads: junction polygons, roundabout entry/exit, merges using new lanes | gameplay-engineer B | `Packages/GameCore/Sources/TrafficAI/**` | T-098 |
| T-102 | Art research + style guide from openly licensed reference (Geograph, Wikimedia), asset list, licence plan | art-audio | `docs/ART.md`, `docs/CREDITS.md` | - (parallel) |
| T-103 | Gameplay depth on new physics: drift/near-miss scoring, kerb/surface penalties, events C8, HUD C12 | gameplay-engineer A then platform-ui | `GameCore/Scoring/**`, `GameUI/Sources/GameUI/HUD/**` | T-095 |
| T-104 | Settings: assists, steering preset, graphics quality (C10, C11), save migration | platform-ui-engineer | `Packages/GameUI/Sources/GameUI/Settings/**`, `Packages/GameServices/Sources/GameServices/Saves/**` | T-093, C10 |
| T-105 | Memory release (T-080) + tile streaming skeleton (create ahead/release behind) | performance-engineer | `Packages/GameWorld/Sources/GameWorld/Run/**` | T-100 interface agreed |
| M3 | | | | |
| T-106 | Material library: PBR textures (ASTC), shared materials, facade atlas; asset manifest + licences | art-audio | `Packages/WorldAssets/Sources/WorldAssets/Resources/**`, `docs/CREDITS.md` | T-102 |
| T-107 | Lighting + sky: IBL per time of day, sun shadows, grounding shadows, fog, shader warm-up | gameplay-engineer C | `GameWorld/Sources/GameWorld/Lighting/**` (new), `Effects/**` | T-100, T-106 |
| T-108 | Instancing + LOD: street furniture via MeshInstancesComponent, tile LOD levels, vehicle LOD/material merge | performance-engineer | `GameWorld/Sources/GameWorld/Run/**`, `GameWorld/Sources/GameWorld/LOD/**` (new) | T-105, T-100 |
| T-109 | Vehicle visuals: body pitch/roll from dynamics, wheel spin/steer, tyre smoke and skid marks, brake lights | gameplay-engineer A | `GameWorld/Sources/GameWorld/Vehicles/**` (new; move VehicleSync here) | T-095 |
| T-110 | Feel (T-075) on top of the new physics: shake, FOV, sparks, audio for slip and kerbs | gameplay-engineer A + art-audio | `GameWorld/Sources/GameWorld/Effects/**`, `GameServices/.../Feel/**` | T-109 |
| T-111 | Device perf pass on iPhone 13: budgets in section 3, quality tiers, thermal; report | qa-engineer + performance-engineer | `docs/reports/T-111-*.md`, tests only | T-107, T-108 |
Notes
- Ownership splits avoid shared files: A owns Driving + Vehicles + Effects, B owns pipeline + RoadNetwork + Traffic,
  C owns Geometry + Lighting, performance-engineer owns Run + LOD. Moving `VehicleSync.swift` to `Vehicles/` is done
  by A in T-109 with performance-engineer's agreement (T-105/T-108 must not touch it).
- `Package.swift` changes (none expected; new folders are inside existing targets) stay with the architect.
- Still open from M1 and unaffected by the above: T-079 (UI), T-082 (portrait camera; fold into T-107's camera work
  if convenient). T-041 is absorbed by T-093. T-075 becomes T-110. T-078/T-076 are absorbed by T-100.
- Max 3 agents at once (HANDOFF): run A (driving), B (pipeline/roads) and art-audio in parallel during M2; C starts
  when T-097 has a first v2 route file.
- Risks: (1) touch-screen drifting may not feel good: T-094 decides with on-device presets before tuning keys lock;
  (2) junction polygons from OSM at Charlie Brown's need per-junction overrides in `data/levels` (designer verifies);
  (3) M1 ghosts/input logs become stale (C9 handles it, no player data lost); (4) device perf is unmeasured so far:
  T-111 must happen on a real iPhone 13, which needs the user's device.
