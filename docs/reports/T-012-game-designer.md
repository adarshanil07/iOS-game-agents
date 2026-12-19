# T-012 game-designer report: achievement renames and 9+ event fill
Owner: game-designer · Branch: worktree-agent-a542c63239cdab889

## 1. achievements.json
- Names changed, ids the same: `ach.first_escape` is now "Clean Getaway", `ach.escapes_25` is "Vanishing Act", `ach.gold_all_r1` is "North Circular Gold".
- Added a `description` field to all 24 entries, copied word for word from GROWTH.md 1.3. `ach.first_escape` = "Shake the Tail for the first time." Before this change the file had no descriptions, so I added them to every entry to keep the schema the same across the file.
- `_rule` now says names and descriptions must not use any word in `modes.json competitiveSwitch.whenFalse.forbiddenPlayerFacingWords`. I checked all 24 by hand: none do.
- Points, stats and thresholds are unchanged. The total is still 680.

## 2. events.json
- New field on every event: `shownWhenCompetitiveFeaturesEnabled` ([Bool]). An event is scheduled only if the build's flag value is in that list. Rules are in `_buildRule`.
- `ev_launch` and `ev_a12_showdown` list [true] only. Each one now has a 9+ replacement that lists [false] and has `replaces`, the same weeks, the same startDay and the same duration:
  - `ev_launch_drive` (weeks 1-2, specialEvent): "North Circular Fortnight" / "Win a bronze medal on the A406 time trial." It has the same reward as ev_launch (500 Coins + `paint_launch_blue` for bronze or better on r1s1). The reward comes from the player's own result and there is no board.
  - `ev_a12_fortnight` (weeks 8-9, specialEvent): "A12 Fortnight" / "Drive the A12 from Redbridge to Mile End." It has the same reward as ev_a12_showdown (750 Coins for finishing any A12 section) and the same `lockedPlayerText`.
- `ev_clean_licence` and `ev_escape_week` changed from `challenge` to `specialEvent` in both builds. Using one type for both builds keeps the App Store Connect setup the same for 13+ and 9+. The other types are already non-contest: majorUpdate, specialEvent, premiere.
- Added an `appStoreEventTypes` block listing the contest types (competition, challenge) and the non-contest types, so QA can check that no event shown in the 9+ build uses a contest type.
- Result: both builds have exactly one event in each of the 13 weeks. Card text has no forbidden words. The GDD 7b test still holds: D+14 shows `ev_clean_licence` only, and D+91 shows nothing.
- JSON was checked by reading it: no comments, no trailing commas. I could not run a parser because no terminal tool was available.

## 3. Follow-ups for the producer (I did not edit these files)
- GDD §7b, line "Events with competeEntry true exist only with the competitive switch on; in the 9+ build ... that week has no event": change it to "... are replaced by the event that names them in `replaces` (same weeks, non-contest type, own-result reward)". Also add "In the 9+ build no In-App Event uses the Competition or Challenge type."
- GDD §11 decision log: add D-27, "9+ build fills compete weeks with `ev_launch_drive` / `ev_a12_fortnight`; Clean Licence and Escape Week use the Special Event type in both builds". Mark the open item after D-P03 (In-App Event type for the 9+ build) as resolved.
- GDD §6.5 / §11 achievement rows: if the GDD lists the old names anywhere, update them to Clean Getaway, Vanishing Act and North Circular Gold.
- `data/tuning/modes.json` `whenFalse._note`: "(the week has no event card)" is now wrong. Change it to "(the week shows the replacement event from events.json `replaces`)". That file is designer-owned but was not in my task paths.
- GROWTH.md 1.1 and 5.2 (growth-liveops): "not scheduled" should say "replaced by ev_launch_drive / ev_a12_fortnight". In the 5.2 table, Clean Licence and Escape Week should show "Special event".
- security-compliance still needs to do the light check on the three new names (T-012 acceptance), and should also check the two new card titles.
- Engineers: GameCore's event model needs `shownWhenCompetitiveFeaturesEnabled` and an optional `replaces`.
