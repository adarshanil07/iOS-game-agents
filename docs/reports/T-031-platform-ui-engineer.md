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

## Not done / for others
- `SynthFeelAudio` still has the engine/wind mix literals (feel.json `placeholderSynthMix` not read).
- World sky/clear colour (GameWorld). Pedal accessibility-action test not added.
- The DEBUG autopilot (GameWorld) cannot pass roadworks barriers, so it never finishes r1s1 (ends at the 310 s time cap, a real `.ended`). A finish with a best time was not driven by hand; best-time persistence is covered by unit tests (SaveOwner, FileSaveStore).
- Release device tests, VoiceOver pass, Dynamic Island check on a device.
