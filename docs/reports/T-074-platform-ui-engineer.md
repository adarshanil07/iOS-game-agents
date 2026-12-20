# T-074 Show what happened (platform-ui-engineer)

Branch task/T-074-feedback. All changes in Packages/GameUI (Sources + Tests/FeedbackTests.swift) and docs/reports/screens/T-074-*.

## What changed
- Message slot (HUD, top left under Pause, below the build label): near miss "+225 Near miss!", Crash, Wreck, ticket (name, time, Coins).
  Points come from the event, ticket time/Coins from the Penalty, crash/wreck time from the rise in the HUD penalty time (minus tickets in the same frame). Durations: feel.json (`nearMiss.popupSeconds`).
  One slot: highest importance in a frame wins (wreck > ticket > crash > near miss, latest among equals); a lower-importance message never replaces a higher one still showing; it expires by frame time (frozen while paused). Nothing queues.
- Finish: result is applied to the save inside `.ended` handling, then `showsFinishBanner` is set (chequered banner with the time, length = feel.json `finish.slowMoSeconds`, tap skips). Results card shows when the banner ends. Out of time, caught etc. skip the banner. SliceFlowTests only waits longer by about 1 s.
- Results: medal spins in and "New best!" stamps in (Reduce Motion: fades only). "Driven" is now "Driving time".
- Reduce Motion (system or in-game): message and banner fade only, results entrance fades.
- VoiceOver: penalties and "Finished. Time ..." are announced; near misses are hidden from VoiceOver.
- Tutorial camera step: prompt text from tutorial.json only when over the tolerance; otherwise "Cameras check your speed".
- DEBUG-only launch scenarios for screenshots: `-uiScenario msgNearMiss|msgCrash|msgWreck|msgTicket|finishBanner`, `-uiHoldMessage YES`.

## Proposals (not done, not my paths)
- game-designer, data/tuning/feel.json: add `popupSeconds` to `crash`, `wreck` and `cameraFlash` (today a UI fallback of 1.6 s is used, `FeelPopupTuning.defaultPenaltySeconds`), and optionally a `finish.bannerSeconds`.
- game-designer, data/tuning/tutorial.json: camera step prompt is "Speed camera! Slow down to the limit"; add a `promptWhenLegal` field (the neutral text is now a constant in HUDFormatting) and consider dropping "Speed camera!" since the camera banner already says it.
- Slow-mo and the world-side finish moment are T-075.

## Tests (GameUI, simulator iPhone 17e): 86 passed before the last two UI tweaks, rerun after, see handoff
Added FeedbackTests: message choice, values from event and tuning, replacement, expiry, pause, announcements, idle frames do not notify (T-067 tests unchanged and green), finish order (saved before banner, once, no double pay), no banner for out of time/quit, tutorial camera text, Reduce Motion rule.

## Not verified
VoiceOver spoken output on a device, Reduce Motion visuals on screen, the banner over the real 3D scene, a real run's crash/wreck penalty delta (checked with scripted sessions only), the full gate and UITests, other iPhone sizes and large Dynamic Type.
