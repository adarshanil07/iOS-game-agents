# T-118 root cause and fix

Cause (PlayerDriver.resolveBarrier, not a side-road block): at (-3428.9, -1172.06) the car sits in a gap between rt15's left edge slack and the side road's edge, exactly as wide as the car. A held wheel rotated the car on the spot into the wall; the rotated pose overlapped the wall; every later move (reverse too) was rejected because the moved pose was also off the road. Pinned for good. Pure brake alone worked (no rotation happened).

Fixes
- PlayerDriver: in the blocked branch the wheel may not turn the car into the wall (yaw reverts if the turned pose would be off road).
- PlayerDriver: a car already overlapping a wall at the start of a tick accepts its slide, so placed or spawned overlaps can leave.
- RoadGraph+Surface: same-level segment ties go to the nearest segment (inside of a bend read asphalt on a lane divider). Sloped junctions get a least-squares plane (height, normal, level match).
- Tests: DrivingLaneDropTests (withKnownIssue removed, per-input recovery test), DrivingEdgeSweepTests (sweep of every route road left/right edge, 60+ trials, plus overlap escape), RoadSurfaceT118Tests (sloped junction, barrier normal on the line, dividers at a bend).

Side effect for T-119: `carefulDriverInTheEndingLaneMerges` (TrafficFairMergeTests, not my path) now reports "Known issue was not recorded": the 4 s hold bound passes. The old holds were partly this pin. T-119 should remove its withKnownIssue wrapper and re-check BUG-T098b-2.
Perf tests stepTimeWith... flaked once under the full parallel run, pass alone.
