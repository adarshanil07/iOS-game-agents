# T-032 Slice QA report (qa-engineer)

Status: part A done (screens and drive judged from existing evidence); part B not started. Branch task/T-032-slice-qa. Simulator numbers only, never iPhone numbers.

## Already committed before this run
- Part 1 (eb92406): logic tests (speed ceiling, first-run van, manifest, attribution, vanSeed, alias, HUD corridor).
- Part 2 (c87eca5, 1d68f1f): UITests/SliceQAUITests.swift walk-through.

## Method
Evidence in build/ (not committed): shots/, shots/pro/, shots/rel17e/, dv/, drive/ (628 frames), drive2/, drive3/, logs. Screenshots are raw portrait rasters with landscape content (game is landscape), so contact sheets were rotated with a small Swift tool. No new simulator runs were made. Pictures: docs/reports/screens/T-032-*.png.

## Verdict
No blocker found. No major found in the evidence. Menus, pause (all five buttons), quit confirm, settings, credits, results, backgrounding (home screen then back, loading and in-run) all reach a usable state (logs: 3 of 3 UI tests passed, drive capture passed). Evidence for iPad and the small Release device is thin, see "Not verified".

## Bugs
### QA-A1 Road surface edge is drawn as a jagged step where a lane is added
severity: minor · found in: T-032 drive capture (about 4:15 and 4:42 run clock, wall 258-259 s and 285 s)
steps: drive the main carriageway westbound after the second lane change, look at the left road edge ahead.
saw: the left edge of the tarmac steps in blocks (sawtooth notch, flat rectangular patch of road over the grass), also a dark patch at the horizon at 4:42.
spec: GDD 421 "correct lane count, junction shapes, markings" (taper should be a smooth edge).
picture: docs/reports/screens/T-032-ground-patch-jagged-edge.png

### QA-A2 Speed-camera banner says "Slow down to the limit" when already under the limit
severity: minor · found in: first-run van at 930 m
steps: first run, hold gas to 45 mph (limit 50), pass the van.
saw: orange "Speed camera 0 m, 50 mph" plus white "Speed camera! Slow down to the limit" stacked as two banners while the speedometer shows 45 under 50. Both banners say the same thing.
spec: GDD sections 4.6 and tutorial step 4: the cue is a warning; telling a legal driver to slow down is misleading. Suggest the second line only when speed is above limit minus tolerance.
picture: docs/reports/screens/T-032-van-passing.png, T-032-camera-warning-two-banners.png

### QA-A3 Finish line is not visible from the driver's seat, no chequered banner or slow-mo seen
severity: minor (could be major if the feel table is in the slice) · found in: drive3 frames 278 to 285 s
saw: last five seconds show only road and traffic; no line, gantry or banner; results appear straight away.
spec: GDD section 8 feel table, Finish: "Chequered banner, time drops in, slow-mo 1.0 s at 0.4x" (slice item 9 lists finish feel). Not verified whether the effect plays in the frames after 285.2 s because the capture stops at the finish.
picture: docs/reports/screens/T-032-lorry-beside-and-queue.png (last frames of the run)

### QA-A4 Results label "Driven" shows the time, and "New best" shows a time with no medal
severity: minor
saw: results card "Driven 4:42.58 / Penalties None / Points 2,028 / Coins +402 / New best 4:42.58 / No medal". "Driven" next to a time reads like distance; GDD says "time, penalties, points, Coins, medal" and the Clean Licence row uses "Distance".
picture: docs/reports/screens/T-032-results.png

### QA-A5 Traffic passes very close and big beside the player (not a rendering fault)
severity: minor (note for the balancer)
saw: at wall 190 s a blue car cuts in on the left and fills a fifth of the screen and the speedometer; at 4:25 to 4:42 a white lorry stays level on the left for 15 s with its cab cut off by the screen edge, and parts of it overlap the speedometer ring and, at 3:15, the GAS button (HUD draws on top, so no input problem seen).
picture: docs/reports/screens/T-032-blue-car-close-pass.png, T-032-lorry-beside-and-queue.png

## Checked and fine
- Credits screen: OSM, OGL, Crown copyright and sign-font lines present, Continue button works (launch-1).
- "Getting the car ready" with Cancel, countdown 3, 2, 1, GO, "Hold to drive" hint, "Reset car" hint after idle (launch-2 to 6).
- HUD: pause, Skip (first run only, gone after about 50 s), timer, score, speed ring, limit sign, BRAKE and GAS, over-limit and camera banners readable. No overlap of HUD with the pause menu card.
- Pause: Resume, Restart, Reset car, Settings, Quit all present in landscape; Quit asks "Quit this run? Nothing is paid."; Quit returns to the menu, settings opens and Done returns.
- Roundabout (start): flyovers and orange gantry visible from the start, signs and limit change 50 to 40 to 50 appear with the correct HUD limit.
- No gaps, flicker or popping found in 628 frames at 0.3 s to 2 s steps and bursts at 0.2 s. White lane dashes appear and vanish between frames only because they pass under the camera.
- Lane drops (about wall 125 to 150 s and 256 s): the road widens/narrows without gaps; QA-A1 is the only visual fault. No warning sign or HUD cue for either lane drop was visible; the spec for the slice does not require one.
- Queue near 3.8 km: vehicles are visible as small shapes at the horizon about 3 to 4 s before the player reaches them at 45 mph (T-032-queue-at-horizon.png), but without brake lights or a sign. At 50 mph (22 m/s) I judge reaction time tight but possible; a measured distance was not taken (frames carry no distance).
- Gate time: testPauseMenuAllFiveButtonsThenQuit (66 s) is now behind QA_FULL=1; the other two normal tests took 20.5 s and 11.9 s (about 32 s).

## Not verified
- iPad and small-iPhone layouts (only the iPhone 17 Pro evidence exists here; rel17e shows launch and countdown only).
- Pause on the small device, results on the small device, accessibility audit.
- Exact distance of the queue sighting and the finish effect (capture ends at the finish).
- Part B items (Release timing, memory, 9+ variant, name audit).

## Known issue (not a blocker)
- BUG-T032-01: r1s1.route.json carries the old attribution text ("© OpenStreetMap contributors, ODbL"). Already tracked as T-020d. The credits screen shows the correct full text too.
