# T-044 Integration contracts and T-031 wiring guide
owner: technical-architect · 2026-12-19 · decisions: D-A17, D-A18

## Contract changes
| File | Change |
|---|---|
| `CoreContracts/Events.swift` | New `GameEvent.cameraPassed(CameraID)` (D-A17) |
| `CoreContracts/SaveGame.swift` | "Display only" comment on `SectionBest.bestPoints` |
| `GameWorld/Contracts/RunSessionDriving.swift` | `restartError` (default nil for fakes); clearer `restart()` and `addObserver` comments |
| `GameServices/Contracts/Services.swift` | `FeelPlaying.warmUp()` and `stopAll()`; `FeelPlayer` already has both |
| `Config/App.xcconfig` | `ASSETCATALOG_COMPILER_APPICON_NAME = AppIcon` |

No `switch` needed the new case: every `switch` over `GameEvent` has a `default`. No `Package.swift` or project change is needed: GameUI already links GameCore, GameWorld and GameServices, and the App target links all four packages.

## Before T-031 can finish
1. **gameplay-engineer: emit `cameraPassed`** (next section). Nothing sends it yet.
2. **game-designer: Time Trial `trafficSeed` has no runtime source.** It exists only in `data/levels` (r1s1 = 1406001), which is not in the app, and the route file does not carry it. Suggested: `modes.json: seeds.trafficSeedBySection` = `{ "r1s1": 1406001 }`, with a test that it equals the level file. GameUI reads it through its own `TuningFile` view. No literal in code.
3. **gameplay-engineer (T-027): in-game Reduce Motion.** `RunWorldView` sets `session.reduceMotion` from the system setting only, so the in-game switch has no effect on the camera. Suggested: `RunWorldView(session:reduceMotion:)`, effective value = parameter OR system.
4. **game-designer: GDD 4.6.1 wording.** It says a pass also resolves when the player leaves the van's carriageway. The contract ends it when they are back on the carriageway at or past the van (reason in D-A17). Step 4 still cannot stall. Please align the sentence.

## Emitting `cameraPassed` (gameplay-engineer, `Enforcement/CameraEnforcer.swift`)
Add `var reportedPassed = false` to `Pass`. Append the event only when it is false, then set it. The existing `pass = Pass()` reset (camera more than `hudWarningDistanceMetres` ahead again) starts the next pass.
- **Fixed camera:** inside the existing `EnforcementGeometry.crosses(... camera.triggerLine)` branch, straight after `resolve(...)`, whatever `resolve` did.
- **Mobile van:** read `passes[camera.id]?.lastRemaining` **before** the `abs(remaining) > activeRadius` check and before `warn` overwrites it. If it was > 0 and `remaining` is now <= 0, the pass is over: append after the detection block and after `markPassed`. In the far branch, append before clearing the pass.
- Do not use `lastRouteDistance` for this: it is nil after a tick off the carriageway, so the crossing can be missed beside r1s1_van4.
- `Simulation+Running.swift` already forwards it through `default`. Add no points, `RunStats` or state.

Tests: one event each for a legal, a ticketed and an unseen van pass (unseen also has 0 `cameraPassedLegally` and 0 tickets); ticketed: the event comes when the van is passed, not at the ticket; off the carriageway beside the van and back on past it = 1; reverse back over the line and forward again = still 1; inactive van or eastbound camera = 0; legal and ticketed fixed camera = 1 each, after the outcome event; `FeelPlanner.cues(for: [.cameraPassed("v")])` is empty.

## Wiring guide for T-031
**Starting a run**
- `RunSession.load(setup:tuningSource:routeSource:firstRun:reduceMotion:)` is `async throws`; `RunSession.bundledSources()` gives the two sources. `AppServices.makeSession` is synchronous today, so make it `async throws` (GameUI owns it), show a loading state, and show failures. Draw `RunWorldView(session:)` in place of `GameWorldView()`. Own the load task and cancel it when leaving.
- `RunSetup` for the slice: `.timeTrial`, `["r1s1"]`, `"nippy"`, `ranked: false`, `seed` = the section's `trafficSeed`, `vanSeed: UInt64.random(in: .min ... .max)` drawn per attempt, `gameClock` converted from `world.json: gameClock` (1 = Monday, so Tuesday 14:00 = weekday 2, 50 400 s). Fail on an unknown weekday or time.
- `firstRun: !tutorialCompleted`, read once when the run starts.

**Restart and Drive again**
- `session.restart()` keeps the same van spot. Use it only to restart the first-run tutorial. For a normal Time Trial, "Restart" and "Drive again" build a new session with a fresh `vanSeed` (D-P10). This costs a load screen; a faster in-place version would be a later GameWorld task.
- After `restart()`, if `session.restartError != nil`, show "Could not restart this run" with only a way back to the menu. Do not call `resume()`: it would continue the old run. Log the error type only.

**End of run and the save**
- Apply the result in one place: `RunViewModel.handle(_:hud:)` on `.ended(result)`. It arrives once per run. Do not also apply from `session.result`, `onChange` or `ResultsView`.
- `Economy.apply(result, to: save, economy:, progression:, modeRules:)` with values from `CoreTuning.load`. `payout` is already inside `result`; never call it again. Quit and implausible runs return the save unchanged.
- First-time medal Coins are added by `apply`, not by `result.coinsEarned`. Show the save's Coins difference, or a separate medal line.
- **Lost-update risk:** `SettingsModel.persist()` loads, edits and saves across `await`s. A second writer doing the same for Coins can overwrite it, or be overwritten. Use one main-actor owner of the in-memory `SaveGame` (settings, tutorial flag, progress) that loads once and queues whole-value saves in order. Test: change a setting and end a run together; both survive.
- `bestPoints` is for display only; nothing is submitted in the slice.

**`SaveLimits` (GameServices, yours to change)**
- Replace `minimumSeconds: Double` with `minimumSecondsBySection: [SectionID: Double]` from `modeRules.saveLimits.minPhysicalSeconds`. In `SaveRepair`, a section missing from the map clears that best time (fail closed). `maxCoins` = `economy.saveLimits.maxCoins`, `maxXP` = `progression.saveLimits.maxXP`, `knownCars` = `cars.cars` ids, `controlScale` = min...max of `controls.pedals.sizeScaleOptions`, `colourBlindModes` from `hud.json`.
- If tuning fails to load, show the load error and never build the store with made-up limits.
- `FileSaveStore(directory: FileSaveStore.defaultDirectory(), keys: KeychainSaveKeyStore(service: <bundle id>), limits:)`. `repairedFields` text stays neutral: "Some progress could not be read and was reset".

**Feel**
- Build `FeelPlayer.live(tuning:mphPerMps:)` with `mphPerMps = 1 / world.mphToMps`; call `warmUp()` while loading.
- Observers get no call on frames without events, so call `feel.react(to: [], hud: session.hud)` every unpaused frame for the engine and wind, and `feel.react(to: events, hud:)` from `handle`.
- Call `stopAll()` on pause, on leaving a run and when the scene is not active. The HUD phase stays `.running` while paused, so `react` alone never silences the engine.
- `RunSession` already draws the camera flash. Do not draw a second one from `onVisualEffect`.

**Tutorial**
- In `TutorialController.handle`, step 4 completes on `.cameraPassed` only; drop `.cameraPassedLegally`, `.cameraFlash` and `.ticket` once the emission is merged. Update `TutorialAndModelTests`.
- Trigger: `hud.camera?.distanceMetres` is already limited to cameras that enforce the player's carriageway. Nothing else is needed.
- Step 3: pass `hud.nearestTrafficAheadMetres.map(Double.init)`. The "contract gap" comment in `RunViewModel` is out of date (D-A14).

Credits, HUD colours (`statusColoursByColourBlindMode`), `placeholderSynthMix`, BuildLabel and the pedal test need no contract change.
