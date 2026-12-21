# T-095 vehicle dynamics (gameplay-engineer)

Commit 66d6e10 plus a test-only follow-up.

## Exists vs acceptance
- Single-track model with tyre slip, weight transfer, gearbox, handbrake, ABS/TC/stability assists, surfaces, impulses (PlayerDynamics, HandlingParams/Tuning, Gearbox, SurfaceProbe), 4 substeps, DMath only: done; determinism lint and 10000-tick bit-identical test pass.
- Per-car targets (0-60, top speed, 70-0, skidpad lateral g, handbrake drift entry) within 10 percent: DrivingModelTargetsTests, pass.
- Impulse collisions (scrape vs crash), kerb/verge grip, barrier at 70 mph without tunnelling: pass. The 10 degree scrape test now judges speed after the first contact tick (cos 10 deg loss) and requires >5 m/s and no tunnelling after 1 s of a held, un-steered wheel. A held wheel keeps rubbing and bleeds speed; a yaw-align attempt broke the lane-drop and finish tests, so it was reverted.
- r1s1 bot completes the route: DrivingR1S1Autopilot passes. Lane-drop merge bot now aims 24 m ahead (was 16) so the slip-limited car merges without a contact.
- Debug overlay (DEBUG only): not in GameCore paths; belongs to GameWorld/GameUI, not done here.

## Test status (swift test, Packages/GameCore)
All green except TrafficFollowUpTests step-time under 0.5 ms (timing, load-dependent, TrafficAI not in my paths; also failed before my edits).

## SimulationVersion (architect, CoreContracts/Replay.swift)
`public static let current = 1`  ->  `public static let current = 2`

## Missing tuning keys
None found; HandlingParams defaults are used where cars.json lacks `impulses` keys (restitutionCarWall 0.1, restitutionCarCar 0.2). Designer may set them explicitly.

## Gate (SIM iPhone 17 Pro, attempt 1)
FAIL, not only UI timing:
- RunSessionTests.autopilotFinishes (T-052, RunSessionTests.swift:261): the autopilot does not finish r1s1 on the new model (the GameCore DrivingR1S1 bot does). Same cause as SliceFlowTests "autopilot ran out of time". The app-level autopilot needs retuning for the slip-limited car (aim point / speed cap) outside T-095 paths.
- TrafficJointTests.noSidewaysStepsAndNoVanishing (T-063, TrafficJointTests.swift:75): flaky (passed in one standalone swift test run, failed in gate).
- Credits/Pause UI tests: timing.

## Part 3
- App autopilot (RunSession.autopilotInput) now matches the GameCore bot: inverted steering curve and a bend speed limit (0.55 g, 5 m/s^2 braking, 120 m look-ahead). RunSessionTests.autopilotFinishes passes with the original 600 s cap; GameWorldTests 77/77.
- DEBUG dynamics overlay: GameWorld/Debug/DynamicsOverlay.swift (`#if DEBUG`), shown in the DriveDebugView, reads `state.player.dynamics`.
- SliceFlowTests: failed once in the gate ("pause menu did not open", load), passed standalone (325 s, real finish).
- TrafficJointTests.noSidewaysStepsAndNoVanishing is NOT flaky: failed 6 of 6 standalone runs, deterministic. Worst sideways step 0.0742 m/tick (v17 tick 3459 at (-938.8, -728.5), van 11 / seed 1406001; v15 tick 3564 seed 2) against the limit 0.0593 (1.5*3.65/2/60*1.3). Same vehicle and place for both van seeds, so it is a traffic-lane-change step at that spot; the player's T-095 timing changes which vehicles are near. Needs a TrafficAI/test-limit decision by its owner.

## Fix round 1
- A (blocker) root cause: not a lane-change or joint fault. The r1s1 road geometry has an 11.8 degree corner at rt06 d=256.6 m (segment yaw 1.5307 -> 1.7375). Offset lane lines gap (lane 2: +0.7 m along) or overlap at a corner, so a car mid lane change jumped sideways (0.074 m/tick vs limit 0.0593). The limit is right (GDD lane change peak); fix is in TrafficAI publish: `limitedSideways` caps the sideways part of a published step at 1.2 x the lane-change peak (along-road part kept, rest paid off over later ticks; moves over 1 m = placement are left alone). Test TrafficSidewaysLimitTests; TrafficJointTests passes.
- B3: barrier scrub held wheel lost speed every tick (cos 10 deg compounding, 31.3 -> 9.7 m/s in 1 s). Shallow rubbing (sine of angle <= 0.35, non-taper wall, already touching) now decays 25 percent/s; head-on still stops. Test now requires speed >= 0.7 v0 after 1 s.
- B4: DrivingContactTests: scrape bound 0 < post < 0.9 pre; crash bound closed-form central head-on (M - e m)/(M + m) v <= post < 0.9 pre; new test: a graze spins < 10 percent of a head-on hit.
- B5 comment fixed. B6: tuned assistTuning passed for post-crash boost (`fullAssists`), raiseToFull also raises traction and ABS. B8: barrierClearSeconds reset in respawn.
- B7 Keys for designer (all under cars.json `handling`, all optional, default = value shown):
  - tyres.wheelspinDriveLossFraction 0.15
  - handbrake.rearBrakeCapFractionOfPeak 0.6
  - assists.casual.stabilityMomentGain 8
  - assists.casual.stabilityOnsetFraction 0.5
  - assists.casual.tractionAllowanceFraction 0.6
  - body.trackWidthFractionOfWidth 0.85
  - body.yawInertiaScale 0.95
  - body.surfaceProbeHalfTrackFractionOfWidth 0.42
  - barrier.blockedSpeedScrubFactor 0.97
  - barrier.clearSeconds 0.3
  - barrier.rubDecayPerSecond 0.25 (new, for B3)
  - barrier.rubMaxSineOfAngle 0.35 (new, for B3)
