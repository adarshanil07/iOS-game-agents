# T-098b QA: two regressed GameCoreTests, decided on intent

## 1. DrivingLaneDropTests.heldLanesOnlyScrape: a real, older bug, not a T-098 data bug
- "verge" at the stop point is CORRECT: r1s1.route.json rt15 left edge is one 4 m verge band, kerbs on, no hard shoulder.
- The car (rt14 lane 0, held straight) ends 3.2 m left of rt15 lane 0's centre (1.4 m past the edge) at (-3428.9, -1172.06), rt15 d about 119 m, beside side road sd1321597070_256252306_f. The drivable-area wall (RoadEdges.offRoadPoint via locate) stops it there.
- It is PINNED: steer right, brake, reverse, 9 s of recovery inputs, position unchanged to 1e-13. Same pin at the merge base 889281b (checked in a worktree). It was hidden because verge had no drag, so throttle kept "speed > 1" true on a car that did not move. T-098's real surface drag exposed it.
- Test change: "speed > 1" kept for every lane except rt14 lane 0 (its 0.49-0.72 m/s is the drag, not the cause). New `heldLeftLaneOnRt14IsNotPinned` states the real intent (a held lane must not trap the player) inside `withKnownIssue`; it fails loudly when fixed. Not loosened anywhere else.
- **BUG-T098b-1** (high, owner gameplay-engineer, RoadEdges/PlayerDriver or the side-road block at that mouth): held rt14 lane 0 pins the car on the rt15 verge for good. Test: DrivingLaneDropTests/heldLeftLaneOnRt14IsNotPinned.

## 2. TrafficFairMergeTests.carefulDriverNotHeldOrHit
- Not a TrafficAI change. The test's driver (AutopilotPort, nearest lane wins) starts exactly on rt01's centre line, 1.825 m from both lanes: a float tie. The mitred lane poses nudged it, so the driver now takes rt01 lane 0 (was lane 1). Lane 1 reaches rt14 lane 2 (outer, does not end); lane 0 reaches rt14 lane 1, the lane that ENDS at 3.8 km. Old code: 0 s hold on 37/37 seeds; new: holds of 1-4.2 s because the driver now really merges. Joint geometry (laneEnds, continuation, offsets) is identical old vs new (probed).
- Fix: `carefulContacts(startLane:)` places the player in rt01 lane 1 (pinned, no coin flip). The original test (outer lane) keeps its 4 s bound and passes.
- Contacts: baseline (pre-T-098, 37 other seeds) already had 2 scrapes (0.33, 0.79 m/s), so "no contact at all" on 7 hand-picked seeds was luck of tuning. Re-pinned to "no non-scrape and no scrape above 1.5 m/s" (observed max 1.31), with comment. Lane-drop test on seed 1406001 stays strict (no contact).
- New `carefulDriverInTheEndingLaneMerges` (startLane 0): hard-contact check is live; the 4 s hold bound is in `withKnownIssue`. **BUG-T098b-2** (medium, TrafficAI merge, gameplay-engineer or designer decision): an ending-lane driver is held up to 5.6 s (seed 90210), 4.03 s (31337). If 4 s is not meant for the ending lane, the designer should say so.

## 3. Cap probe
`TrafficSidewaysCapR1S1Tests` (3 seeds, 300 s, autopilot): 0 firings each. Passes.

## Results
swift test (filtered 3 suites): 11 tests pass, 2 known issues.
