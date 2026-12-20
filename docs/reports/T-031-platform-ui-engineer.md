# T-031 slice integration (platform-ui-engineer)

## What now works
- Launch -> credits splash -> first launch (no `tutorialCompleted`) goes straight into the r1s1 Time Trial with the tutorial; later launches show the menu (Coins and best time shown).
- `Shell` (RootView.swift) owns the screen: menu, loading, run, failure. A run builds a real `RunSession` through `AppServices.makeSession` (async, cancellable). Each attempt (start, Restart, Drive again) draws a fresh random `vanSeed`; `seed` comes from `modes.json seeds.trafficSeedBySection` via `ModeRules.trafficSeed`; game clock from `world.json`. `firstRun = !tutorialCompleted`, read once at start. Only the first-run tutorial restarts with `session.restart()`; a failed restart shows "Could not restart this run" with only "Back to menu" and never resumes.
- Failures shown with a way back: tuning or save-store build failure at launch (Try again), run load failure (Try again, Back to menu), restart failure, save repaired ("Some progress could not be read and was reset", dismissible) and save write failed (notice on the menu).
- Save: `SaveOwner` is the single main-actor owner of `SaveGame`; `mutate` is synchronous in memory, writes are whole-value, serial and coalesced. `SettingsModel` and the tutorial flag go through it. `.ended` is applied once in `RunViewModel.runEnded` via `Economy.apply`; results show the save's Coins difference, best time and "not counted" for rejected runs.
- `SaveLimits.minimumSecondsBySection` (GameServices), built with everything else from tuning in `GameConfig.saveLimits()`; unknown section clears the best time. Keychain service = bundle id.
- Feel: `FeelPlayer.live`, `warmUp()` at load, `react([])` every unpaused frame, `react(events)` in `handle`, `stopAll()` on pause, quit, leaving the run and when the scene is not active. Settings push haptics, Reduce Motion and effects volume into feel. T-029 shoulds: `loopsNeedRestart` only after reset/interruption, `lastHeat` reset in `stopAll`.
- Tutorial: step 4 ends on `.cameraPassed` only; step 3 reads `nearestTrafficAheadMetres`. HUD tritanopia colours come from hud.json. Credits decode per file and the splash shows a note when a file failed.
- BuildLabel is DEBUG-only and top-leading. Debug launch args (`-uiFreshSave`, `-autopilot`, `-uiScenario`) are `#if DEBUG`. No ads, purchases, analytics or leaderboard calls; `NoAdsProvider` and `DisabledLeaderboards` only.

## Changed lines to know
- `GameView` calls `RunWorldView(session:reduceMotion:)` (T-043 merged into this branch).
- Merged `task/T-046-events-traffic` (cameraPassed, seeds) and `task/T-043-junctions`.

## Final pass (last)
- Real finish proven: `SliceFlowTests` drives r1s1 with the DEBUG autopilot (first-run tutorial, pause and resume, then the finish). Results show "Finished" (4:33.77, no penalties, +402 Coins), the menu shows Coins and `Best time`, and both are identical after a relaunch. Wait bound 400 s; the test passed in about 296-315 s. Cost to the gate: about +5 minutes (the old run-to-time-cap test took about 37 s of waiting in the same place), so the gate is roughly 8 minutes now instead of 3.5. It only waits because the simulated run takes about 285 s at 1x.
- Pedal accessibility: hosted SwiftUI elements cannot be read in a unit test, so the hold logic is a small `PedalHold` struct (both touch and the VoiceOver activation use it) with unit tests (`PedalAccessibilityTests`), and the UI test checks that "Gas pedal" and "Brake pedal" are buttons on screen. Finding: ControlsView/HUDView put an identifier on the container, which overrides the children's identifiers (`gasPedal`, `brakePedal` are not reachable by id, only by label). Left as is because existing UI tests use "controls" and "hud"; worth a follow-up.
- Screenshot fix found by looking: the pause panel was clipped top and bottom on a landscape phone. It now has one column when tall, two columns when short, and scrolls if still too small. Screens are saved by the UI test itself when `TEST_RUNNER_SLICE_SHOTS_DIR` is set (raw portrait pixels, rotate with `sips -r 270`): docs/reports/screens/T-031-{tutorial,driving,pause,results,menu}.png. No Dynamic Island overlap: HUD controls start at x=74 pt, clear of it, in the simulator (iPhone 17 Pro, landscape). Not checked on a device.
- Release simulator build: succeeded, no compiler warnings (one tool note from appintentsmetadataprocessor). The binary has no "-autopilot", "-uiFreshSave", "-uiScenario" or SLICE strings, and the BuildLabel text is absent (only the empty `BuildLabel` type name remains).

## Not done / for others
- Menu still shows the text "Internal build" under the title (Screens.swift, not DEBUG-gated); decide before external TestFlight (naming and security audit).
- `SynthFeelAudio` engine/wind literals: done earlier per the brief (placeholderSynthMix read).
- World sky/clear colour belongs to GameWorld.
- Release device tests, VoiceOver pass, Dynamic Island check on a device.
- Identifier override on the controls and HUD containers (above).
