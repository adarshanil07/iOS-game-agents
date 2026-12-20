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

# Part B (internal TestFlight check) - qa-engineer, branch task/T-032-part-b at 7450c91
Simulator numbers only. Debug build for runs on iPhone 17e (iOS 27.3), Release builds for the simulator (arm64 + x86_64) for items 4 and 7.

## Item 4: Release and 9+ builds (done)
- Release and Release with COMPETITIVE_CONDITION=NINE_PLUS_BUILD both build: BUILD SUCCEEDED, zero compiler warnings (only the Xcode tool notice "appintentsmetadataprocessor: Metadata extraction skipped, no AppIntents.framework" which is not a code warning).
- `strings -a` on both Release binaries: no match for autopilot, uiFreshSave, uiScenario, DebugLaunch, "Slip Away", "internal build". DEBUG launch arguments are compiled out (AppServices.swift, DebugLaunch is `#if DEBUG`).
- 9+ binary: otool -L shows no GameKit (the 13+ Release binary does not link GameKit either, nothing uses it yet).
- "Internal build" label in Release: the HUD label "Slip Away · internal build" (BuildLabel, RootView.swift:298) is DEBUG only and is an empty view in Release. The MENU still shows the working title "Slip Away" with the subtitle "Internal build" (Screens.swift:243-245), not DEBUG-gated, in Release and in 9+. Accepted for internal TestFlight (working title is known); must go before external.
- Note: Release is built with `-profile-generate -profile-coverage-mapping` (seen in the swiftc line of the log). Probably the scheme's code-coverage setting; irrelevant for archive but Release numbers in this check are slightly slower than a real archive.

## Item 7: name audit (done)
`tools/MapPipeline/.build/release/map-pipeline audit --banned secrets/banned-names.txt <Release .app>` on both builds: 58 files, 6 hits each, only entries 10 and 11 (entry 11: AppIcon60x60@2x.png, Assets.car, binary, two WorldAssets textures kerb/road, byte matches of a short name in binary data; entry 10: binary). Both are the accepted exceptions of T-055. Audit of `strings -n 8` of both binaries (readable runs of 8 or more characters): 0 hits. No other entry hit. Names were not printed.

## Item 3 and 2 evidence: real run on 17e, autopilot at 45 mph (Debug), 111 frames at 2.5 s
- Whole run 0 to 4:33 : no crash, no ticket, no stop below 40 mph. Speed dips 44, 41, 40 mph around 3:29 to 3:37 (clock) only; recovers to 45 within 5 s. Cars at 3.7 to 4.3 km pass on the left or sit ahead in the queue; no car cut into the player lane in any frame. T-072 looks fixed in this run (one run, one speed, autopilot only: a human at 50 mph is not covered).
- Cars overtaking on the left fill up to a third of the frame (3:32, 3:47, 4:18) and overlap the speedometer ring; HUD draws on top and stays readable.
- QA-A2 is fixed: the camera warning now shows "Cameras check your speed" under 50 mph.
