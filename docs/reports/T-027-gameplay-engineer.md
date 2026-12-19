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
