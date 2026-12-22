# M2 QA report (qa-engineer, 2026-12-22)

Build: main at 62fd94a, Debug, iPhone 17 simulator (landscape), derivedData build/qa (deleted after). Driven by XCUITest (UITests/M2QAPassUITests.swift, opt-in with TEST_RUNNER_QA_M2=1) because no tap tool exists for simctl. Screenshots: docs/reports/screens/M2-*.png (rotated to landscape).
Counts: 14 pass, 3 fail, 12 blocked / not done (see below). Blocking bugs: 1 (M2-BUG-A) plus 1 risk to confirm on device (M2-BUG-B).

## Bugs
### M2-BUG-A Button steering pads cover the speedometer, limit sign and gear (T-126)
severity: high · blocks M2: YES (visibly broken during a run when the option is chosen; waive if button steering is hidden until fixed) · seed: n/a
steps: 1. Fresh launch, Continue. 2. Pause, Settings, Steering style, Buttons, Done, Resume. 3. Look at bottom left.
expected: LEFT/RIGHT pads clear of the HUD (GDD 12.5 layout) · actual: both pads sit under and over the speed circle, the 50 sign and the GEAR box, hiding LEFT/RIGHT labels and the speed digits partly.
evidence: screens/M2-T-126-button-steering.png, M2-hold-gas-3s.png. Steer buttons exist (accessibility "Steer left"/"Steer right").

### M2-BUG-B Abort on non-silent launch: AVAudioEngine RPC timeout (D-P26, known)
severity: high (device unknown) · blocks M2: only if it reproduces on a real iPhone; simulator audio server on this Mac is stalled
steps: launch without -uiFreshSave, Time Trial. Result: SIGABRT on queue game.feel.audio-engine, FeelEngineHost.prepareGraph (FeelOutputs.swift:265) via AVAudioEngine.mainMixerNode, _ReportRPCTimeout. Reproduced once (DiagnosticReports LondonDrive-2026-12-22-034301.ips). Unchanged by T-131 moving it off main. Needs the device cold-boot check in the plan.

### M2-BUG-C Graphics Low and High look identical (T-126), unconfirmed
severity: medium · blocks: no. In the tutorial spawn spot with Low then High chosen from pause settings, screens/M2-T-126-quality-low.png and -high.png show no visible difference (shadows, haze, draw detail). Could be a very subtle diff or not applied mid-run; check on device or with a side-by-side at distance.

### Observations (not filed)
- Run clock keeps counting while the car stands still on "Hold to drive" after GO (0:09, 0:48 seen). Likely intended time trial rule; confirm against GDD.
- Autopilot run time 4:35.57, "No medal" (above the 215 s bronze limit); autopilot holds the speed limit so this is not a clean drive. Medal mapping not checked at gold/silver/bronze.
- Settings rows are named Driving assists (Full default), Steering style (Drag, Buttons), Steering sensitivity, Graphics quality (Automatic, Low, High). No tilt option shown: pass.

## Checks (plan sections)
1 End to end
- pass Splash and Continue (Continue hittable; no abort with silent audio)
- pass Fresh launch goes into tutorial run (menu is not shown on first launch by design)
- pass Menu has Time Trial and Settings; coins and best shown (M2-overview-menu.png)
- pass Countdown, GO, car on road, traffic present (M2-overview-start.png, run shots)
- pass Autopilot finishes r1s1 (280 s wall), results: Finished, 4:35.57, points 2,028, coins +602, New best, Drive again, Next (M2-overview-results.png)
- pass Next returns to menu
- pass Relaunch keeps progress: coins 602, best 4:35.57 (read before the BUG-B abort)
- fail Non-silent launch aborts in simulator (M2-BUG-B)
- blocked Clean-drive time 2:45-3:35 (needs human drive)
2 Driving feel: blocked (no multitouch/drag input; needs device). Gas hold 3 s reaches 31 mph, gear 2, rev bar fills: pass.
3 Traffic: pass traffic visible on road in several run shots; blocked Charlie Brown's close look, lane drops (autopilot shots only, no stalls or contact penalties: results Penalties None).
4 HUD: pass gear digit changes (N, 2, 3), rev bar with redline marker, speed and limit; blocked drift pill, banked/lost, pause-during-drift, VoiceOver labels (need slides). Pill covered by GameWorld/GameUI unit tests, not re-run here.
5 Settings: pass rows present and readable; pass quality options Automatic/Low/High; pass steering Drag/Buttons; pass no tilt option; pass button steering UI appears (but fail M2-BUG-A); fail/inconclusive Low vs High (M2-BUG-C); blocked persistence of settings after relaunch (UI tests wipe the save; non-fresh launch hits BUG-B), blocked sensitivity feel, tampered save.
6 Pause and background: pass pause and resume 10 times fast (HUD intact, M2-after-10-pauses.png); pass Home then return: paused menu or HUD present (M2-after-background.png); blocked lock/unlock, iPad run.
7 Screenshots: done M2-overview-menu/start/results, M2-T-126-settings (M2-settings-*.png), M2-T-126-button-steering, M2-T-126-quality-low/high, M2-pause-menu. Not taken: T-121-lit-prop (needs -worldPreview, T-115 not landed), T-103b-hud-drift and -banked (no drift reproduced), M2-overview-charlies/flyover/night (no free camera). Overview of the flyover is visible in M2-T-126-quality-low.png.
8 Wrap-up: not run: scripts/gate.sh (the T-120 gate passed), iPad smoke, accessibility audit.
