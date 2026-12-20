# T-067 HUD redraws, pause, results and save message (platform-ui-engineer)

Commits: one per item (1+4 share a commit because both edit RunViewModel and its tests).

1. Redraws. `RunViewModel.frame` assigned `processor` and `tutorial` on every call. Now `processor`, `lastInput` are
   `@ObservationIgnored`; `tutorial` notifies only when what a view reads (active step id and prompt, highlight,
   finished) changes; `tutorial.update` is skipped once finished; `accessibilitySteer` is assigned only on change.
   Measured with `RedrawTests` (tracks everything HUDView and ControlsView read, 100 idle frames at 125 fps):
   before 100 of 100 frames woke observers (about 125 per second); after 0 of 100. A test fails if an idle frame
   notifies, another proves a started tutorial still notifies when its prompt changes.
2. Pause. `UITests/PauseUITests` pauses and resumes 20 times on a live autopilot run. All runs (20 rounds, test
   total 21 to 26 s, 20 rounds about 14 s):
   - before item 1, no load: 2 of 2 passed (slowest round 0.72 and 0.74 s)
   - before item 1, 15 `yes` processes: 3 of 3 passed (0.77 to 0.82 s)
   - after item 1, no load: 2 of 2 passed (0.77 and 0.81 s)
   - after item 1, 15 `yes` processes: 3 of 3 passed (0.69 to 0.88 s)
   The {-1, -1} hit point did NOT reproduce, before or after, so the cause stays unknown. My load was started and
   stopped by pid and none was left running. Not proven: heavy load from full xcodebuild builds, which my `yes` load is
   not (it takes CPU but no disk or simulator work). Two earlier runs of this test died with "Test crashed with
   signal kill/term" while another team gate ran on a different simulator; the log showed the runner
   tapping the "hud" container, then nothing for 20 s. Unexplained, one passing re-run each.
   Fix to the tests: `waitUntilHittable` (exists and hittable, polled every 0.1 s, 30 s limit that fails) is used
   before Pause in SliceFlowTests and CreditsUITests. A first version with `XCTNSPredicateExpectation` polled once a
   second and made 20 rounds take 55 s; the own poll brings it to 14 s. The new test costs about 22 s of gate time.
3. RootView: `Shell.sceneIsActive` mirrors scenePhase; a run that finishes loading while inactive goes through
   `appBecameInactive()` (pauses when `pauseAutoOnBackground`, silences feedback). Tests in `BackgroundStartTests`.
4. "Not counted" now uses `RunPlausibility.rejects(result, rules: core.modeRules)`. Tests: rejected short finish
   shows it (existing), honest caught run that earns nothing does not (new).
5. Save notice now reads "Progress could not be saved. The game will try again the next time something changes."
