# T-022 Road network: notes
owner: gameplay-engineer

## What was built (Packages/GameCore/Sources/RoadNetwork)
- `RoadGraph(sections:) throws` and `RoadGraph(routeFile:) throws` implement `RoadQuerying`. `startPose` is non-optional. Errors (`RoadGraphError`): no sections, empty route path, unknown format version, duplicate road, route-path road missing or not role route, degenerate road (under 2 distinct points, no lanes, non-positive width), no speed limits, bad junction link, non-positive route length.
- Storage is flat: segments, lane offsets and a uniform grid (40 m roads, 64 m solids). Queries do not allocate (`successors` and `lanes` return stored arrays).
- Extras beyond the protocol: `junctions`, `signals`, `geometricLength(of:)`, `role(of:)`, `routeOffset(of:)`, `opposingRoads(of:)`, `roadIDs`. Cameras (fixed and vans) are passed through as data in file order.
- `StraightRoad` now has a `startLine` and its `startPose` is the middle of that line (as in route files), facing along the road.

## Decisions to check (spec was silent)
1. `length(of:)` returns the drivable length (side roads cut at their block); `geometricLength(of:)` gives the full centre line. `locate` and `successors` honour the block.
2. Lane centre: lane 0 left-most, lateral positive right of travel; `RoutePosition.lateralMetres` is measured from the carriageway centre line (not lane 0).
3. `locate` ranks roads by lane-centre offset and height difference (3D), so a bridge and the road under it are separated when the caller passes the real `y`. If a caller always passes y = 0, a point on a bridge still finds the bridge when nothing is under it. `maxDistance` is measured from the road area, not the lane centre (same as StraightRoad).
4. `routePosition`: `onRouteCarriageway` / `onSideRoad` come from the nearest road within 30 m; distance, lateral and yaw come from the route road (searches up to 300 m, else nil). On the opposing carriageway both flags are false and routeYaw is the route heading.
5. Cover: a point is under cover when inside a cover-zone outline and `y < clearanceHeight`. Line of sight is blocked by a building (its height band) or a zone slab (clearance to deck, 5 cm margin); a solid that contains an endpoint does not block (a car on the deck, a ramp).
6. `signal(controlling:)` applies to every lane of the stop line's road; with several stop lines on one road the nearest to the start wins (r1s1 rt18 has two: 20.4 m and 34.5 m).
7. Unknown road limit: 30 mph (`RoadGraph.unknownRoadLimitMph`), only for ids that do not exist.
8. Route data observations: the r1s1 underpass zones cover rt16 and rt18 but not rt17 (the middle piece); worth a pipeline check (T-020 owner).

## Timing (debug build, Mac): `locate` 2.8 us average; line of sight + routePosition 52 us together. Test bounds are 200 us and 400 us.
## Contract changes needed: none. Possible later: a placement field on camera data (T-020c note), and a distance parameter on `signal(controlling:)`.

## Fix round 1: Enforcement failures after merging main

Root cause: not StraightRoad. `VanPlacement.count` (T-025) returned `vansPerSection` whenever the mode was in
`mobileVan.modes`. Main's `data/tuning/enforcement.json` (T-035) now lists `timeTrial` in `modes` and limits Time Trial
vans to `timeTrialSections` (`r1s1`), so every Time Trial run on another section (the tests use `t1s1`) expected vans
and threw "no van candidates". The T-025 gate passed only because the tuning predated T-035. Fix in
`Sources/Enforcement/VanPlacement.swift`: vans need the mode in `modes`, and Time Trial also needs a listed section,
as the `_modesNote` in the tuning says. StraightRoad's start pose/line change is unrelated; no tests were changed.
