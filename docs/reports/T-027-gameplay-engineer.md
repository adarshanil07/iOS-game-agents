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
