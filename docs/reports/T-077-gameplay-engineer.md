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
