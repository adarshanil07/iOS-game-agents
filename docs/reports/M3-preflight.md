# M3 TestFlight preflight (internal build)
Owner: app-review-preflight. Candidate: 387fdda (worktree m3freeze), version 0.3.0 build 3. Release, iOS Simulator, unsigned. Nothing archived, uploaded or sent to App Store Connect.
Verdict: **not ready (1 blocker)**. Limits: no tap automation was available (no idb, axe, XcodeBuildMCP or cliclick), so screens past launch were not walked.

| # | Check | Result |
|---|---|---|
| 1 | Release build (sim) | pass: BUILD SUCCEEDED, no warnings. DerivedData deleted afterwards. |
| 2 | Debug strings (testflight.sh pattern `autopilot\|worldDrive\|worldPreview\|worldFullscreen\|DriveDebugView\|debugStats\|uiFreshSave\|uiScenario\|DebugLaunch`) | pass: 0 hits in the executable. I ran the pattern by hand, not `verify-app`, because that command loads the ASC secrets. No debug.dylib in the bundle. |
| 3 | Crash on iPhone 17 | **FAIL (blocker)**: see B1 |
| 4 | Crash on iPad Pro 11 (M5) | pass for 25 s idle on the menu. It never reached a run, so audio was not exercised. |
| 5 | iPad layout | pass with a nit: the menu is portrait and pinned to the top (title, Time Trial, Settings), with about 75% empty gradient below. Not broken or clipped. See preflight-M3-ipad-2.png and -3.png. Polish for later. |
| 6 | New app icon | not verified: the home screen was not captured. The bundle has AppIcon60x60@2x and 76x76@2x~ipad, and the plist names "AppIcon". |
| 7 | Screens walk (onboarding, run to results, pause, settings, tilt fallback text, relaunch persistence) | not done (no tap tool). iPhone launches into a "Getting the car ready" screen, then a run with HUD, Pause, Skip and "Hold to drive" (preflight-M3-iphone-1.png, -2.png). iPad launches to the menu. Please confirm that first-launch difference is intended. A human needs 10 min on a device or simulator for the rest. |
| 8 | Privacy | pass: no permission prompt on either device. PrivacyInfo.xcprivacy is bundled. No usage-description keys in Info.plist. Tilt uses Core Motion, which needs no prompt. |
| 9 | Hidden features (2.5) | pass: no launch-arg hooks in the binary (scan above). |
| 10 | What's New text (docs/store/testflight-M3-whats-new.txt) | pass: accurate for an internal tester note, no other companies named, no placeholders. Uses "Slip Away" (matches the menu). Real-map buildings mention is fine (OSM credit is bundled in routes). Check that the claims ("2,500 buildings", "new sounds") match the build. |
| 11 | Info.plist | pass: 0.3.0 (3), min iOS 26.0, iPhone landscape only, iPad all orientations. |

## B1. Crash about 25-60 s after launch on iPhone 17 (guideline 2.1)
- Seen 3 times (2 with both simulators booted, 1 with the iPhone alone). Each time it was SIGABRT on queue `game.feel.audio-engine`.
- Stack: `FeelEngineHost.start(volume:completion:)` closure -> `FeelEngineHost.prepareGraph(_:)` -> `AVAudioEngine.mainMixerNode` -> AudioToolbox `_ReportRPCTimeout` -> abort.
- Reports: ~/Library/Logs/DiagnosticReports/LondonDrive-2026-12-23-062557.ips, -062652.ips, -062820.ips. Screenshots: docs/reports/screens/preflight-M3-iphone-2.png (run) and -5.png (after the crash).
- Likely cause: the audio engine graph is built and queried on a background queue while the audio server does not answer (simulator audio device or interruption). Whether it also happens on a real device is unknown. Either way the build must not abort when audio hangs. The audio code is new in M3 (engine, skid, wind, traffic).
- Owner: platform-ui-engineer (FeelEngineHost, GameServices audio). To confirm, qa-engineer should run the Release build on a physical device for 2+ minutes of driving.
- Not a blocker by itself, but needed before a tester report is trusted: confirm that sound plays at all.

## Housekeeping
- Screenshots: docs/reports/screens/preflight-M3-{iphone-1,2,4,5,ipad-1,2,3}.png.
- Simulators shut down. build/DerivedData in the worktree removed. Worktree is clean.
- No M2 preflight report exists in docs/reports (only M3-release-plan.md mentions one), so this report follows the agent's output format.

## Producer addendum (2026-12-23 06:40): B1 classified as environmental
build-runner ran the M2 Release build (tag m2.1) the same way. It aborts identically about 24 s after launch, with the same stack (AVAudioEngine.mainMixerNode → AURemoteIO::Cleanup → _ReportRPCTimeout, "Apparently deadlocked"). The M3 candidate aborts the same way at about 27 s. This Mac's simulator audio server has been stalled since 2026-12-22 00:20 (D-P26), and M1 and M2 audio ran on real devices. B1 is therefore this Mac's simulator, not an M3 regression. A real device decides it: the user runs the Release build on an iPhone for 2 minutes before uploading. The manual walkthrough items (onboarding, pause, results, settings, tilt text, icon) are still open for the user's device check.

## Re-run 8f24a20 (T-144 audio probe)
Verdict: **ready** for TestFlight on the simulator evidence, with the manual device items below still open.
- Build: Release simulator build succeeded, no warnings. Version 0.3.0 (3).
- iPhone 17, no args: the app was still alive after about 175 s (past the old 25-60 s abort window). It ran a run scene silently with HUD (preflight-M3-rerun-iphone-1.png, -2.png). No new LondonDrive*.ips in DiagnosticReports (5 old ones only). B1 is closed on the simulator.
- iPad Pro 11-inch (M5), 65 s: alive, no new crash report. Menu layout unchanged (portrait, pinned to the top, empty space below; preflight-M3-rerun-ipad-1.png). Polish only.
- Debug-string scan on the built executable: 0 hits. No debug dylib in the bundle.
- Screens walk (onboarding, results, pause, settings, tilt text): not done. No UI-automation tool was available (no XcodeBuildMCP, axe, idb or cliclick). Still manual.
- Still open for the user: sound plays on a real iPhone (this Mac's simulator audio is stalled, so sound was not tested here), and 2+ minutes of driving on a device.
- Open question from the first run: iPhone opens straight into a run and iPad opens to the menu. Confirm this is intended.
