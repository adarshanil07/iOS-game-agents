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

## Item 2: finish banner, medal, results over the real road (done, 17e, autopilot run)
- Chequered banner "Finished! 4:33.22" appears top centre over the real road about 0.3 s after the timer stops at 4:33.1 and stays about 4 s. It covers only the top centre strip (timer area). Pedals, pause, camera warning and the road ahead are not covered. Time on banner = results card time = last timer value (4:33.22).
- Results (17e landscape): Finished 4:33.22, Driving time, Penalties None, Points 2,028, Coins +1,102, then after about 1 to 3 s "New best! 4:33.22" and Bronze medal with icon. 273.22 s is between silver 270 and bronze 310 (T-071): Bronze is correct. Card fits, buttons Drive again and Next visible. QA-A4 is fixed ("Driving time", medal row exists).
- Observation, minor: banner stays about 4 s but feel.json finish.slowMoSeconds says 1.0 s (design: banner length = slow-mo length). Slow-mo itself is T-075 (known). Not filed as a bug; confirm banner length intent with game-designer.
- QA-A3 (no finish feel) is now partly fixed: banner present, world-side slow-mo still T-075.
- Near-miss messages: points jump seen at several places (e.g. 48 to 152 at 0:30, 199 to 304 at 0:59, 345 to 450 at 1:23), and the "Pass close for points" tutorial hint shows at the same time in the same top slot. The near-miss popup itself was not caught in a frame (it lasts about 1 s and the capture interval was 2.5 s; the second run with burst windows missed because wall time differs from run clock by about 3 s per run). So near-miss, crash and ticket popups over the real road are NOT VERIFIED. The autopilot run has no crash or ticket.

## Pictures (docs/reports/screens/)
T-032b-finish-banner-results.png (banner, results, late results with New best and Bronze), T-032b-queue-3p8km-sheet.png (traffic 3:29 to 3:58 clock), T-032b-tutorial-camera-sheet.png (camera banner fixed, QA-A2).

## Bugs found in part B
None new (no blocker, no major, no minor filed).

## Not verified (ran out of turns, or the simulator service broke)
- Item 1: iPad and the large-text check on the 17e were not run. Only the 17e landscape run (splash, countdown, tutorial hints, HUD, finish banner, results) was seen, all fine. Pause, menu, settings, and tutorial on 17e were seen in part A only on 17 Pro. A launch of the -uiScenario screenshots on the 17e failed with "CoreSimulatorService connection interrupted" (simctl), so the scenario shots and the iPad boot did not happen.
- Item 2: near-miss, crash, wreck and ticket popups over the real road (see above).
- Item 5: memory after three runs, the hitch/frame test and tap-to-countdown were not measured in part B (part A: 2.4 s).
- Item 6: the QA_FULL walk-through was not run in part B.
- Release and 9+ were built and audited but not launched on a simulator.
- Item 3 covers one autopilot run at 45 mph only.

# Part C (internal TestFlight check) - qa-engineer, branch task/T-032-part-b
New opt-in UI test file UITests/DeviceCheckQAUITests.swift (TEST_RUNNER_QA_C=1; C1 flow, C2 scenarios, C3 banner timing). Debug build, simulators only.

## Item 1: iPad (A16, iOS 27.3), landscape (done)
- Splash/credits, loading, countdown, HUD, pause (Resume, Restart, Reset car, Settings, Quit all present and hittable, 328x58 pt buttons), pause settings, quit confirm (popover), menu, menu settings: all complete, nothing clipped or unreachable. Run, pause and quit work. Quit returns to the menu; second run starts from the menu.
- Message popups (near miss, crash, ticket, wreck) and finish banner/results through -uiScenario: all fit, top-left slot clear of Pause/Skip, banner top-centre. Pictures: T-032c-ipad-run-pause-menu.png, T-032c-ipad-messages-finish.png.
- Minor (cosmetic, MIN-C1): on iPad the menu and pause card stay phone-sized (menu buttons 320 pt wide on a 1180 pt screen, HUD pedals and speed ring same size as the phone): usable, looks small. The results card sits in the lower half of the screen in the scenario capture instead of centred.
- Note: XCUITest/simctl screenshots of iPad landscape are the raw portrait framebuffer rotated 90 degrees (not an app bug); my contact sheets are rotated back.
- Observation (not a bug, for the producer): the first launch of the iPad simulator ran the app in PORTRAIT (device was in portrait; the Info.plist lists landscape only but has no UIRequiresFullScreen, so iPadOS may allow portrait/resizable windows). The portrait layout was fine (HUD, pedals, speed ring all visible). Apple may reject Landscape-only iPad apps without UIRequiresFullScreen only as a warning; flag to release-manager.
- Autopilot first run starts straight from credits (fresh save has no menu step): by design, tutorial run.

## Item 7: finish banner length (done)
Measured by polling the `finishBanner` element in the finishBanner scenario with no captures: 1.00 s, 0.96 s (and 0.95 s with a screenshot every poll in the scenario). The app does exactly feel.json's 1.0 s. The roughly 4 s seen in part B was the slow capture loop (3D scene plus a screenshot every 0.1 s on the main thread stretches wall time vs the run clock). Not a bug.

## Item 2 and 4: iPhone 17e (landscape), normal size and accessibility-large (done)
Normal size: menu, settings, run HUD, pause (five buttons), quit confirm popover, near miss/crash/ticket/wreck popups, finish banner and results card: all fit, nothing clipped (T-032c-17e-normal-messages-results.png). The Quit confirm popover covers the Restart and Settings buttons of the pause card while open (standard popover, Quit run reachable).
Accessibility-large (content size set back to large afterwards): menu, pause card, quit popover, message slot, finish banner all usable (T-032c-17e-largetext-menu-pause.png, T-032c-17e-largetext-hud-results.png). Findings:
- MIN-C2 minor: results card at accessibility-large truncates the row label "Speeding tic..." and wraps "Drive again" onto two lines; values and both buttons still readable and tappable.
- MIN-C3 minor: at accessibility-large the ticket and wreck/crash message pills and the penalty badge ("+5.0 s") sit tight against the Debug-only "Slip Away - internal build" label and each other (the ticket pill touches the "+5.0 s" badge). The label is DEBUG only, so Release is clearer. HUD texts (Skip, message pill, timer) do not scale with the text size at all (fixed fonts): acceptable for a driving HUD, but note for the accessibility story.
- MIN-C4 minor / not fully verified: in landscape the Settings sheet shows about 3 rows at accessibility-large; Haptics and About rows need scrolling. Done is visible; I did not scroll to prove the rest is reachable.

## Item 3: Release and 9+ builds launched on the 17e (done)
Method: each Release .app (13+ and 9+) was swapped in for the Debug app in the test products and driven by C4 (new test, drives the installed bundle id) with `-uiFreshSave YES -autopilot YES -uiScenario results -uiHoldMessage YES`. Both builds: credits, Continue, countdown, HUD ("Hold to drive", 0 mph: autopilot ignored, the results scenario ignored, no "internal build" HUD label), pause with all five buttons, Quit, menu, Time Trial, second countdown and run: pass (27 s each). The debug launch arguments change nothing in Release or 9+. Menu still reads "Slip Away / Internal build" (known, working title). Test products were restored to the Debug app afterwards.

## Item 5: QA_FULL pause walk-through on iPhone 17 Pro (done)
TEST_RUNNER_QA_FULL=1 testPauseMenuAllFiveButtonsThenQuit: passed in 65.3 s (all five buttons present and hittable, settings and Done, Reset car, Restart, Quit confirm and dismiss, Quit to menu, menu settings, relaunch lands on the menu).

## Item 6: memory over repeated runs (done, Debug app, iPhone 17e simulator) - BUG-C-MEM (major)
Test C5 (start from menu, drive 10 s with autopilot, quit, idle 6 s at menu), footprint of the app pid sampled every second (`footprint`, the Debug build):
menu footprint after quit, rounds 1 to 5: 81, 97, 113, 128, 144 MB (RSS 555, 580, 601, 622, 642 MB). In-run values the same sequence: 79, 96, 112, 129, 144 MB. It grows by a constant 15 to 16 MB for every run started and quit; nothing is given back at the menu or while idle. A first, separate 3-round run (tap-to-countdown test) showed the same climb (30 to 111 MB).
`leaks` on the app after 3 runs and 90 s idle at the menu: only 491 leaked blocks / 29 KB (of 75 MB malloced; footprint 111 MB), so this is memory kept alive (retained scene, entities, textures, sessions or caches from earlier runs), not classic leaks. No `heap` or Instruments breakdown was taken (out of turns): the owning engineer should look at what a quit run's RunSession / RealityKit scene / WorldAssets keep.
- BUG-C-MEM major, found in T-032 part C. Steps: launch Debug on 17e, run, Pause, Quit, Time Trial, repeat 5 times while watching `footprint <pid>`. Expected: footprint returns near the first menu value after quit (no growth per run). Actual: +15.5 MB per run. A 4.5 min run may keep more. Not a blocker for an internal build with a few runs per session (about 20 restarts would add 300 MB), but it should be fixed before external testing. Not measured on a Release build or a real device (Release numbers could differ). Test aid: UITests/DeviceCheckQAUITests.swift testC5_memoryRounds (TEST_RUNNER_QA_C=1, QA_ROUNDS, QA_TAIL).
- Picture: none needed (numbers).

## Result of part C
Pass for internal TestFlight, with one major (BUG-C-MEM) and minors MIN-C1 to MIN-C4. No blocker found.
No product code was changed. Opt-in tests added in UITests/DeviceCheckQAUITests.swift (C1 to C5).

## Not verified in part C
- Banner length inside a real 3D run without captures (measured in the scenario only: 1.0 s).
- Message popups over the real road at iPad or large-text sizes (scenarios render on black, as agreed).
- Settings sheet scrolling at accessibility-large; larger accessibility sizes (AX3 to AX5).
- Memory in Release or on a device; what exactly is retained.
- iPad portrait or windowed multitasking layouts (portrait only glimpsed on the first launch); real VoiceOver.
- performAccessibilityAudit was not run in this part.
