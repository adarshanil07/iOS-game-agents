# T-043 junction surfaces (gameplay-engineer)

Built at geometry build time, no per-frame cost, no new materials or parts (r1s1: 233 parts, 128.6k tris; T-027 had 129k).
- RoadRibbon: optional previous/next direction mitres the end vertices. RouteGeometry.joinedRibbons joins a road's end to another road's start (within 0.5 m, similar width, turn under ~72 degrees; reversed twins are not joined). Charlie Brown's four ring roads now share edges.
- JunctionClipper: kerb and lane-line pieces (sampled every 0.5 m, only where another road is near) are dropped when they lie inside another low road's surface at about the same height (1 m). Flyovers (bridge above 1 m) are not surfaces, so the road below and the deck keep their kerbs/parapets. Lane lines: route beats junction beats side road beats scenery, then data order, so overlapping roads do not erase each other's lines.
- RunWorldView(session:reduceMotion:) committed separately first.
- Tests: JunctionSurfaceTests (r1s1 kerbs never on another road's surface; kerbs and lines remain; crossing clips only the middle; flyover not clipped; chained joint edges coincide; ring mitred; line priority).

Screenshots: T-043-charlie-browns.png, T-043-charlie-browns-close.png, T-043-merge.png (view presets "Charlie close" and "Merge" added to ViewPresets).

## Still wrong (honest)
- No gap-fill patch was built. Small green wedge notches remain where roads meet at an angle (ribbon ends are straight cuts) and some road ends are still square (real data ends, e.g. top right of the close-up).
- Kerb stubs end abruptly at gore points (the slip-road T at the middle of the close-up).
- Lane lines still stop short or overlap oddly in places inside junctions (lines are dropped, not re-routed through the junction).
- The merge view is on the main carriageway beside a parallel slip road; it shows no kerb across the road, but is not a head-on merge.
- Geometry build time in the Debug test run was 6.5 to 10 s in two runs; not compared against a pre-change baseline.

## Fix round 1 (clipper cost, chaining, cancellation)

- JunctionClipper: per-segment uniform grid (16 m cells, segment boxes padded by half width); strips that touch no
  other segment return the whole interval without sampling; touched strips gather their candidate segments once.
- Output identical on real r1s1: 372,147 vertices, 372,147 indices, hash a83e2aa03f10c682, before and after.
- Geometry build of r1s1 (best of 3, iPhone 17e simulator host, Release with DEBUG flag only so tests compile):

| Build | No clipping | Before fix | After fix |
|---|---|---|---|
| Release | 0.021 s | 0.068 s | 0.023-0.025 s (about +10-15% over none, within run noise) |
| Debug | 0.231 s | 5.73 s | 0.54 s |

- Work bound test: segment tests on r1s1 = 445,621 (limit 600,000); a far-apart pair costs 0.
- Chaining is one-to-one (a claimed next road is skipped); RunWorldView onChange now tracks parameter OR system setting;
  RouteGeometry checks Task.isCancelled per road and returns a partial result, RunSession.load's next checkCancellation surfaces it.
