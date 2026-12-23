# M3 QA pass plan (qa-engineer, 2026-12-23)

Planning only. Nothing here has been run. Start only after the running gates finish and T-140b, T-129 and T-128b have merged (no builds while a gate runs). Target: iPhone 17 simulator, DEBUG, about 50 min; plus one iPad run. Results go in qa-coverage.md, bugs in bugs.md (ids M3-BUG-n), report in M3-qa-report.md (same layout as M2). Screenshots: docs/reports/screens/M3-*.png, each one Read and described before filing.
Lesson [qa-engineer]: compare the acceptance list row by row with what is on screen; a missing effect is not minor.
Scope: T-134/135 buildings, props, materials, sky; T-136 Low vs High; T-130/133 HUD; T-120b traffic; T-128/128b tilt; T-129 tuning; T-139 icon; T-140/140b audio.

## 1. Automated checks (lean)
Run once each, in this order, after the code is merged:
- [ ] `scripts/gate.sh` on main (build, zero warnings, all package tests). Record counts. Run `swift test` per package only if the gate fails.
- [ ] Existing XCUITests via the gate or the app scheme: LaunchSmokeTests, PauseUITests, SliceFlowTests, CreditsUITests (silent, -uiFreshSave). All must pass on iPhone 17 and then on an iPad simulator (App Review runs iPhone apps on iPad).
- [ ] performAccessibilityAudit on menu, settings, HUD (button-steer mode), results. Fix or file each issue.
- [ ] Opt-in, reuse and extend only: UITests/M2QAPassUITests.swift with TEST_RUNNER_QA_M2=1 (screenshots to TEST_RUNNER_SLICE_SHOTS_DIR). Add one opt-in `M3QAPassUITests` (TEST_RUNNER_QA_M3=1) that only produces the section 3 shots (rename M2 names to M3-*); no new assertions beyond the M2 ones.
- [ ] Replay checksums: the T-120b note says traffic fixtures may have been regenerated. Confirm the regenerated fixtures carry a commit note, and that no other replay checksum moved without a GDD or tuning change.
- [ ] Name audit and ManifestCoverageTests green (T-134 buildings, T-140 audio files); app size delta within T-140 (audio <= 6 MB).
- [ ] Test to ADD once T-129 merges (not written yet): an inverted `sensitivityRange` (min > max) in controls.json falls back to the built-in default range, in both InputProcessor and SaveRepair (one parameterized test, cases: min > max, min == max, NaN, negative). Also: a tampered save with a sensitivity outside the range is clamped to the shared range.
- [ ] Tests to ADD once T-140b merges only if its tests lack them: missing clip falls back to synth; manifest absent does not crash.

## 2. Re-checks of M2 fails and blocks
- [ ] M2-BUG-A (button pads cover HUD, T-132/T-133): button mode on iPhone 17 and iPad, largest Dynamic Type; speed, limit sign, gear, rev bar clear of pads; two-line message clear of the cluster. Shot M3-button-steering.png.
- [ ] M2-BUG-B (AVAudioEngine RPC abort, T-131): launch without -uiFreshSave, start Time Trial, read the log for SIGABRT or RPC timeout; check DiagnosticReports has no new LondonDrive ips. Repeat with the wired clips (T-140b). Cold-boot case is device-only (section 4).
- [ ] M2-BUG-C (Low and High identical, T-136): same spot, same camera, Low then High from pause settings, within 1 s. Shots M3-quality-low.png, M3-quality-high.png; differences named (shadows, haze, prop density, render scale). Relaunch: quality persists.
- [ ] T-138 black capsule at the left edge: drag mode, High quality, first 5 s of a run; none visible. Shot M3-drag-zone-high.png.
- [ ] M2 blocked: settings persistence after a non-fresh relaunch (quality, steering, sensitivity, assists); tampered save (bad steeringPreset, NaN sensitivity) loads; relaunch keeps coins and best time.
- [ ] M2 blocked HUD: drift pill live, banked, lost; pause during a drift shows no stale flash (T-130); drift end plus "Finished" both announced. Needs slides: simulator only covers the flow, real slides are device-only.
- [ ] M2 blocked: Charlie Brown's close look, lane drops, no stalls (T-120b). Use `-uiScenario` if present; else autopilot shots every 5 s (QA_DRIVE) around km 0.4 and 1.0-1.3. (-worldPreview/T-115 is deferred.)
- [ ] M2 observations: medal mapping at gold/silver/bronze still unchecked; run clock while standing on "Hold to drive" (confirm in GDD).

## 3. Simulator walkthrough with screenshots
Setup: build once, install, boot iPhone 17, `-uiFreshSave YES` for 3.1 to 3.4, plain launch for 3.5.
3.1 Look (T-134/135, materials, sky)
- [ ] Start of r1s1: buildings extruded with facades and roofs on both sides, none floating or inside-out, no text on shopfronts. M3-start-buildings.png
- [ ] Charlie Brown's roundabout: buildings and props, traffic on the ring. M3-charlies.png
- [ ] Mid-route (about km 2) and the flyover: LOD pop-in not visible at normal speed; props not inside the road. M3-midroute.png, M3-flyover.png
- [ ] Sky and haze: no black or magenta gaps at the horizon, props lit by sky light. M3-sky.png
- [ ] Cars: player car and two traffic types show materials (paint, glass, tyres), no flat grey. M3-cars.png
- [ ] Compare with the T-135 before shots and M2-overview-start.png; any regression is a bug.
3.2 Quality: paired Low and High (section 2); Automatic shows the tier chosen. Frame times are device-only.
3.3 HUD (T-130/133): gear, rev bar, speed, limit, chain, boost, lane-ends hint in drag and button mode. M3-hud-drag.png, M3-hud-buttons.png
3.4 Settings: Driving assists, Steering style (Drag, Buttons, Tilt), Sensitivity (lowest and highest feel different), Graphics quality. The simulator has no gyro, so Tilt must fall back to drag with no crash or dead picker row. M3-settings.png, M3-tilt-fallback.png
3.5 Flow: splash, menu, Time Trial, finish via `-autopilot`, results (medals vs D-46: gold 165, silver 185, bronze 215, cap 320), Retry, Menu, kill and relaunch keeps progress. M3-menu.png, M3-results.png
3.6 Pause and background: pause 10 times fast; Home during a run returns paused, audio resumes; lock and unlock; tilt stops on pause. M3-pause.png
3.7 Icon (T-139): home screen in light, dark and tinted appearance; readable at 60 px; matches T-139-icon-sheet.png. M3-icon-light.png, M3-icon-dark.png, M3-icon-tinted.png
3.8 Audio wiring only: log shows clips loaded from WorldAssets and no fallback lines; -uiFreshSave stays silent (SilentFeelAudio); autopilot run does not hang or abort. Sound quality is device-only.
3.9 Wrap-up: log scan `xcrun simctl spawn booted log show --last 10m --predicate 'process == "LondonDrive"' --style compact | tail -40`. Verdict for the `m3` tag: no open high or critical bugs; list waived items.

## 4. Device-only items for the user (real iPhone)
- [ ] Tilt feel (T-128): centre at the natural holding angle, dead zone, left/right symmetry, sensitivity extremes, no centre drift over 3 minutes, stops on pause, background and incoming call; both landscape orientations correct (not mirrored); no permission prompt; works with Reduce Motion and large text.
- [ ] Audio (T-140/140b): engine bands crossfade by rpm with no clicks at loop points or band changes; pitch moves about +-15%; tyre skid follows slip and stops cleanly; wind rises with speed; traffic bed quiet and flat; balanced loudness, no clipping on speaker or headphones.
- [ ] Audio robustness: cold-boot the phone and launch at once (M2-BUG-B risk); call, Siri, alarm, backgrounding and return; silent switch; headphones plug and unplug; Bluetooth connect mid-run.
- [ ] Graphics: Low vs High visibly different; 60 fps (120 on ProMotion) at Charlie Brown's with traffic and buildings on both; Automatic picks a sensible tier; heat and battery over 15 minutes. Note device model and iOS version.
- [ ] Buildings at speed: no pop-in, shimmer, z-fighting or flicker on facades.
- [ ] Haptics: kerb, slip, near-miss, drift banked and lost; haptics off silences all.
- [ ] Touch feel in both steering modes; thumb reach of pads and pedals; button mode on the smallest phone owned.
- [ ] Drift pill live, banked and lost on real slides; pause mid-drift.
- [ ] Icon on the real home screen in light, dark and tinted modes.
- [ ] Interruptions: incoming call mid-run, notification banner, low-power mode.
- [ ] TestFlight install of the m3 archive; first launch; a saved game from M2 still loads.
