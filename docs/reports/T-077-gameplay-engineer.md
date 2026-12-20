# T-077 and T-076 (gameplay-engineer)

## Cause (proved by test before fixing)
`GroundCoverageTests` casts vertical rays on a 0.75 m grid across +-30 m of every route and opposing road (up-facing triangles of any material, tiles that have content). On the old code it failed at the first tunnel portal (rt15/rt16, x -3675 z -1177 to -1198) in 1.8 s.
The old ground cut dropped quad-tree cells whose centre was within `halfWidth + 0.4` m of the trench centreline polyline, down to 0.5 m cells. That is a rounded, stepped shape that does not match the straight, mitred wall base. So: grass cells vanished beside and between the cuttings (the central strip), the cut ran past the portal ends in a half circle, and a 0.4 to 0.9 m strip beside the wall top had no ground at all, so sky showed through.

## Fix (Packages/GameWorld/Sources/GameWorld/Geometry/RouteGeometry.swift)
- Ground in tiles that a trench crosses is a 16x16 grid. Each cell is clipped exactly against the trench footprint (one convex strip per ribbon segment, built from the same `ribbon.edge` vertices as the wall base) with half-plane splitting. Crossing points are computed in a fixed endpoint order so neighbouring cells share identical vertices. No skirt, so no grass inside the underpass and no coplanar overlap.
- T-076: lane adds (a wider road starts where a narrower route/opposing road ends, no taper in the data) are now mitred like other chained roads, so both road edges are one straight line across the joint. A kerb (top, back and front faces) runs along the step, joining the narrow kerb to the wide kerb. `RouteGeometry.laneAdds` lists them (r1s1: rt05/rt06, rt06/rt07, rt19/rt20, and the opposing equivalents). Road data is unchanged.

## Tests (GameWorld, run on iPhone Air simulator, all 73 green, no warnings)
- `GroundCoverageTests.noHolesBesideTheRoute`: fails on old code, 1.8 s.
- `LaneAddKerbTests`: same mitre line on both sides of every lane add, and the step kerb is present between the two kerbs.
- `JunctionSurfaceTests`: the pinned r1s1 mesh fingerprint is re-pinned (372,147 -> 364,779 vertices, hash e4c010779860642f) because the ground and the step kerbs changed on purpose. The "no kerb on another road's surface" test now ignores the wide road's own start cap within 1 m of a lane-add line (the clipper models road ends as round caps).

## Budgets (RouteGeometryReport, debug build, simulator)
| | before | after |
|---|---|---|
| tiles / parts | 36 / 232 | 36 / 232 |
| triangles | 124,399 | 121,943 |
| geometry build | 700 to 840 ms | 710 to 760 ms |
The existing "150 draws and 500k triangles" worst-case test still passes. Draw calls are unchanged (same parts per tile).

## Screenshots (QA drive, iPhone Air, rotated upright; the timer shows the run clock)
docs/reports/screens/T-077-before-clock-*.png and T-077-after-clock-*.png at 3:36 (219.3), 3:38 (221.6), 3:41 (224.1), 3:52 (235.2).
- 3:36: blue sky patches left of the road and in the central strip are gone.
- 3:38: the central strip beside the cutting wall is grass; before it was a grey void.
- 3:41: the cutting walls and kerb look identical, no new gaps. 3:52: the blue sliver at the lower left is gone.
- One thing to look at: at 3:36 after, a small green wedge shows at the start of the central strip's wall. It is real ground between the two cuttings at the portal, not a gap.
Also added view presets (Portal in, Cutting, Underpass, Portal out, LaneAdd ...) in `ViewPresets.swift`; the app's preview launch flags only work in a bundled debug window, so I used the drive capture instead.

## Not verified
- The 3:42 vertical slit in the left wall: not reproduced in either build at the captured frames; no oblique-ray test exists (only vertical rays plus shared wall vertices by construction). Possibly fixed as a side effect, unproven.
- Lane add rt19/rt20 (4:15) and rt05/rt06 were not captured on screen; covered by `LaneAddKerbTests` only.
- Roundabout, flyovers, slips, side-road mouths: covered by the vertical-ray test (all pass within 30 m of route/opposing roads) but not by screenshots, and side roads and junction roads are not sampled by the test.
- Full gate not run (producer's job); only GameWorld tests.

# Round 2 (wall slit, strips, step kerb, joins)

## 1. Wall slit (cause and fix)
Cause confirmed by test: `joins()` only mitred `isLowSurface` roads, so consecutive tunnel/underpass roads kept squared ends and the two wall ends on a bend left a wedge. `TrenchJoinTests.trenchWallEndsMeet` (wall-end positions of consecutive trench roads of the same role, both sides) failed with 8 issues before the fix and passes after. `joins()` now also mitres trench to trench (same role only; a trench never joins a ground road). Ground clip, road, wall base and wall all use `ribbon.edge`, so they share the joined edge.
## 2. Trench strips
`Trench.convexPieces`: convex quad stays one strip; concave quad splits from the reflex vertex; bow-tie splits at the crossing into two triangles; zero-area gives none; tiny sliver kept. `TrenchStripTests` (4 tests). A symmetric bow-tie has zero signed area, so the old "skip when area is 0" check is gone (it would have dropped it).
## 3. underKerb
The exemption is now only the step kerb: for the wide road of a lane add, a kerb centroid within 0.25 m (plus 0.05) behind the mitred start line. It no longer covers everything up to 1 m ahead.
## 4. Joins
Same-width successor first; the lane-add candidate (wider next road) only when there is none.

## Mesh fingerprint change
364,779 -> 364,737 vertices (hash 24144a1425fe09f). Per kind, vertices: ground 3,768 -> 3,726 (-42; the fewer, exact strips); kerb, concrete (walls and trench floors), asphalt and all others identical in count. Wall positions at trench joints moved (hash only). Walls: 0 vertices, kerbs: 0, ground: -42.
Budgets: tiles/parts unchanged, so draw calls unchanged; triangles 121,943 -> 121,929 (-14, ground); build time unchanged within noise.

## Follow-ups (not done)
- T-junction hairlines between ground tiles.
- Oblique rays on side roads and junction roads (the coverage test samples only route and opposing roads).

## Round 2 proof (iPhone Air, QA drive, windows 210-245 and 255-262, about 9 shots per second)
Walls checked frame by frame at 3:38.9, 3:40.0, 3:41.0, 3:42.0, 3:43.0, 3:45.0, 3:47.0, 3:50.0, 3:53.0 (every picture opened, left and right wall): no sky slit in either wall; the 3:41 frame that showed the slit before is solid. Pictures: docs/reports/screens/T-077-after2-clock-*.png and T-077-after2-laneadd-*.png (4:12.9, 4:14.9; also 4:16.9 looked at). In the lane-add frames the left carriageway edge and kerb are continuous, no gap; I could not point out the exact step line on screen. Only about 1 of 9 shots per second was opened (a frame every 1 s, plus a few extra).
Seen but not fixed: at 3:53.0 a hairline of sky colour shows between ground tiles at the right (x about 830, y about 370): the known T-junction tile hairline follow-up.
