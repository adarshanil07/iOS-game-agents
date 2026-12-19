# T-027 phase 1: perf spike and route mesh (gameplay-engineer)

## Method
Whole r1s1 route file (86 roads, 2770 buildings, 15 shop fascias, signs, cameras, props) turned into merged meshes: 400 m tiles, one mesh part per (tile, surface kind), shared flat-colour materials, tile-local Float vertices. Built by `RouteGeometry` (pure Swift, tested on the Mac) and `RouteWorldBuilder` (RealityKit). Debug entry: launch the app with `-worldPreview YES -worldPreviewPreset "Charlie Brown's"` (DEBUG only, handled inside `GameWorldView`; App needed no change). Overlay shows frame time and an estimate of drawn parts and triangles from a view-cone test (RealityKit exposes no draw-call counter).

## Numbers (iPhone Air simulator, Debug build, Mac GPU; NOT representative of a device)
| Item | Value |
|---|---|
| Whole scene | 124,411 triangles, 36 tiles, 220 mesh parts |
| Visible at Charlie Brown's view (far plane 900 m) | about 62 draw calls, about 20k triangles |
| Frame time at that view | 16.7 ms avg, 16.8 ms p95 (60 fps, vsync-bound) |
| Geometry build time | about 1.5 s on the Mac (Debug), done off the main actor; mesh creation on main |
Budgets (150 draw calls, 500k triangles visible) hold with large headroom, even for the whole scene (124k, 220 parts). Cull distance is the lever if a device is slow. First launch spends tens of seconds compiling shaders on the simulator (frames 45 to 170 ms until done).
Still needed: real-device numbers (iPhone 13 class), plus a run with traffic, car, effects and the HUD, which phase 2 will add.

## Built
Both carriageways with lane lines (dashed 3 m on 9 m, solid), kerbs, flyover decks with parapets and piers, simple box buildings with triangulated flat roofs, unbranded colour-coded fascias (no names, from `category`), speed signs, camera boxes, props. Ground per tile.

## Known gaps (phase 2 or art)
- Tiles that contain tunnels or underpasses (Charlie Brown's M11 links, x about -3700) have no ground so the road below shows; no trench walls yet.
- Signs, cameras and fascias are boxes, not the USDZ assets (kept for draw-call count; swap to `MeshInstancesComponent` later). No textures yet (asphalt/kerb PNGs unused). Gabled roofs drawn flat. Junction surfaces are the ring/connector roads only (no markings from `markings`, the file has none).
- Debug camera is free-fly (drag to look, buttons to move) with presets; the "Flyovers" preset is rough.
- App/GameUI wiring: nothing needed for the preview; phase 2 needs RootView to host the real session.

# T-027 phase 2: world rendering and RunSession

## Built
- Phase-1 shoulds: preview types are `#if DEBUG`; parapet face hint uses `right * sign` only; duplicate building ids keep the first (no trap); preview loads in `.task {}`; lane lines sit 0.05 m above their own road and overlapping roads get role-based height steps (route 0, junction -0.01, side road -0.02, scenery -0.03) against z-fighting; tests assert the worst visible parts and triangles over every preset, and a RealityKit-side build test checks entities, parts and triangles against the pure geometry.
- `RunSession` (public, `RunSessionDriving`): real `Simulation` on r1s1, `FixedStepAccumulator`, `InputLog` (fingerprint = FNV-1a of the tuning files and route file), weak observers, interpolation with the accumulator alpha, pause without catch-up burst, restart, quit. `RunSession.load` does tuning, route, graph and geometry off the main actor; `bundledSources()` reads the `tuning` and `routes` folders of the app bundle. `RunWorldView` hosts it (reads Reduce Motion from the environment).
- Models: Nippy and traffic from WorldAssets USDZ, scaled to `VehicleState.size` (traffic.json boxes); estate, SUV and cab reuse the saloon, small and delivery vans the van; police reuse the saloon; the helicopter has no model. Signs, fixed cameras and the vans the run picked come from their USDZ (a second `CameraEnforcer` with the same inputs reveals the active vans). Textures: road and kerb/concrete use the WorldAssets PNGs with planar UVs.
- Tunnels and underpasses: quad-tree ground leaves the cut open, with concrete floor strips and retaining walls.
- Chase camera from `view_camera.json` (rigid follow, smoothed offset and yaw lag, FOV and pull-back with speed). Reduce Motion: fixed FOV, no pull-back, half the yaw lag, no speed lines, a soft long dim flash instead of a strobe. `collisionPushInMinDistanceMetres` is decoded but not used (no ray query yet).
- DEBUG launch modes: `-worldPreview YES [-worldPreviewPreset ..] [-worldPreviewHideUI YES]`, `-worldDrive YES` (lane-following bot), `-worldFullscreen YES` (own window above the app UI so RootView's HUD cannot cover the shot).

## Perf (iPhone Air simulator, Debug, Mac GPU shared with other simulators: NOT device numbers)
| Scene | Result |
|---|---|
| Static preview, Charlie Brown's close-up | about 62 parts, about 20k triangles visible (test bound: under 150 parts, 500k triangles at every preset) |
| Driving, chase camera, 25 vehicles, effects | 51 ms avg, 209 ms p95 (19 fps) with three other simulators running; 5 vehicles: 69 ms avg during first-run shader compilation |
Phase 1 measured 16.7 ms in an idle Mac, so this run is dominated by load and shader warm-up, but vehicle draw calls are now the new cost: each clone has about 5 materials (about 125 draws for 25 vehicles). Next steps for the device pass: merge vehicle materials (one per model), `MeshInstancesComponent`, cap `maxActiveVehicles` render distance, and measure on an iPhone 13 class device.

## For T-031 (App and GameUI wiring, not done here)
`AppServices.makeSession` should `await RunSession.load(setup:tuningSource:routeSource:firstRun:)` with `RunSession.bundledSources()`, then show `RunWorldView(session:)` in place of `GameWorldView()` in `GameView`, and set `session.input` each frame. GameUI's frame loop should not also tick the session. Play-test with `-worldDrive YES`.

## Phase 2 fix round 1 (response to T-027-code-reviewer.md)
Run on this Mac, simulator iPhone Air (iOS 26): scripts/gate.sh passed, GameWorldTests 45/45, all bundles green.
Frame rate (debug build, simulator): 59 fps on the Charlie Brown's preview, 60 fps driving with the autopilot (16.7 ms avg and p95, vsync-capped; not a device measurement).

Draw estimate (tile parts + vehicles + props in range + effects), worst case with a full 40 traffic cars plus the player:
| Preset | Before fix | After fix |
|---|---|---|
| Start | 348 | 149 |
| Charlie Brown's | 333 | 139 |
| Flyovers | 340 | 140 |
| Mid | 332 | 123 |
"Before" = 5 parts per vehicle and every prop of the route built. The test budget is 150, so Start has only 1 draw of margin (28 speed-line entities are counted as always on; that is the next thing to batch, in the Later list).

Findings
1. Fixed. `restart()` now reports a failed build in `restartError`, pauses the run and keeps the old one (the RunSessionDriving contract is non-throwing and cannot change). GameUI should show `restartError`; that is outside my paths. Test: restartFailure.
2. Fixed. `RunSession.activeVans` is static and throws; `init` uses `try`. Test: vanErrorsPropagate.
3. Fixed. `MaterialMerge` rebuilds each vehicle USDZ as one mesh with one palette texture (one pixel per original colour, mip-maps off). 5 parts to 1 per vehicle, same colours (screenshot). Lamp emission is lost (diffuse only). Tests: vehiclesAreOneDraw, charlieBrownsBudget.
4. Fixed. `PropStreamer` builds props within 450 m of the player and drops them beyond 550 m, checked every 10 frames. Vans not picked for the run never get a slot. Tests: hysteresis, propsByDistance.
5. Fixed. Cancellation is passed into the detached tasks, with checks before each main-actor step, in `RunSession.load` and `WorldPreviewModel.load`. Tests: loadCancellation, previewLoadCancelled.
6. Fixed with generated shapes only: bollards are a row of white posts, the barrier is two red rails on grey legs, roadworks are an amber panel with cones. Test: propLooks.
7. Partly. `RealityViewCameraContent` has no background-colour setting in the iOS 26 SDK, so the dome stays; front faces are now culled so only the inside is drawn (half the triangles, no double overdraw). The look is unchanged.
8. Fixed. `charlieBrownsBudget` now uses `DrawEstimate` (tiles, max active vehicles x parts, props in range x parts, sky, flash, speed lines).
9. Fixed. No static shared state; each test loads its own session.
10. Not implemented. The GDD asks the camera to move in when a wall or pillar is between camera and car, never closer than `collisionPushInMinDistanceMetres`. It needs an occlusion query against the world mesh (RealityKit scene raycast or a spatial lookup over the route geometry), which is not small. The slice screenshots show no clipping on the chase route. Recommend a follow-up task; the field is still decoded.
Not verified: on-device frame rate and real draw-call counts (no counter in RealityKit; the estimate counts mesh parts), the roundabout/junction look (T-043).

## Fix round 2: missing wheels (ramp, not the merge)

- Cause: the car is drawn flat (yaw only) while the road under it is a 4.5 degree ramp (rt02, y 0 to 6.2 over 78 m). The road swallows the wheels on the ramp (about 9 to 11 % of the section). Proof: with `MaterialMerge` bypassed the wheels vanish at the same spot (screens kept in the scratchpad); with the merge they are present on the flat (8 %, 19 %, 31 %). The instances hypothesis is false: every vehicle USDZ has one identity-transform instance per model and the merged geometry matches the original vertex for vertex.
- Fix: `VehicleSync.pitch` tilts each vehicle to the climb of its last tick (clamped 0.35 rad). `MaterialMerge` now also honours mesh instances and their transforms (no effect on today's assets, protects future ones). One draw per vehicle kept.
- Tests: `VehicleMergeTests` (bounds and triangle count with instances for all six vehicle assets, tyre geometry at the four wheel corners of car_nippy, ramp pitch). The merge tests do not fail on the old merge code because the old merge was correct for these assets; they do fail when wheels are dropped (checked by mutation).
- `charlieBrownsBudget` comment says what is counted (player + 40 traffic) and what is not (police: outside the traffic cap, one saloon draw each; helicopter: no model).
- Speed lines (28 draws) not batched: they move per frame, so one mesh would need a per-frame mesh rewrite, which is not small. Follow-up.
- Follow-ups: hard-coded streaming radii, glass and lamp emission, police allowance in the draw estimate, bridge rt02 ends at y 6.2 but rt03 starts at 7 (route data step of 0.8 m).
- Screens: T-027-driving.png (25 vehicles, 60 fps, 16.7 ms avg, simulator, debug) and T-027-driving-traffic.png (20 vehicles, a van and lorry close ahead with wheels).

## Fix round 3: vehicle pitch
- `VehicleSync.nextPitch` replaces the per-tick `pitch(a, b)`. Slope = climb over distance travelled along the vehicle's heading (so reversing up a ramp gives the same nose-up tilt), held while less than 3 mm per tick is travelled, eased with a 0.12 s time constant and capped at 1 rad/s, clamped to 20 degrees. Uses the fixed tick `dt` (passed from `RunSession`), so it does not depend on frame rate. The 0.8 m step at rt02 to rt03 now moves the tilt by about 2.5 degrees in a tick instead of snapping to the clamp.
- State is two Doubles per vehicle inside `Tracked` (player: one pair), interpolated with the pose; it goes away with the entry on despawn, and is zeroed on a teleport (jump over 8 m) or when an id is reused after despawn. `removeAll` resets the player's.
- Screenshot T-027-ramp.png: the Nippy climbing the r1s1 flyover approach at 9% of the route, body nose-up with wheels on the surface.
- Correction to the screenshots note: the orange object in T-027-driving-traffic.png is not a camera gantry; it is a road-closed barrier on a side road.


## Fix round 4
- `MaterialMerge.placedModels` now throws `badMesh(name)` for a dangling instance (pure helper `resolve`, tested). Merged shadowed `matrix` renamed `entityMatrix`. Triangle counts pinned per asset (all six vehicle assets are 120 triangles) so a loss on both sides cannot pass.
- VehicleMergeTests: first-tick tilt must be <= maxPitchRate/60 (the rate clamp is now tested); new `playerPitchNow` accessor with a test for player tilt reset on teleport and removeAll; id-reuse test asserts a non-zero tilt before despawn.
- Merged task/T-049-lamps. The tyre-corner test passed unchanged (no new tolerance needed).
- Screenshot T-027-driving.png retaken with the new models: player rear (tail lights, wheels) at 49 mph, no flicker; traffic only far ahead at that moment. No van close-up: the van is only placed when the run picks it and there is no preset for it (ViewPresets is outside my paths), so T-049-van.png was not made.
