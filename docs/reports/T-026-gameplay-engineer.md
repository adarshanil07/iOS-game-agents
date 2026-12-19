# T-026 Scoring, Time Trial and economy (gameplay-engineer)

## Done
- `Scoring/`: `ScoringRules` (scoring.json), `NearMissScoring` (R-NM-2/3 pure formulas), `ScoreKeeper`, `Simulation+Scoring.swift` (per-tick: chain window, near misses by overlap end, distance with a high-water mark, speed bonus, clean stretch, finish line, Time Trial cap).
- `Modes/`: `ModeRules` (modes.json medals), `Medals`, `RouteLimitTime` (r1s1 = 242.59 s from the road speed spans), `Simulation+Result` (`makeResult`, replaces the T-023 one).
- `Economy/`: `EconomyTuning`/`ProgressionTuning`, `Economy.payout`, `Economy.medalCoins`, `Economy.apply(_:to:economy:progression:) -> SaveGame`.
- Tests: ScoringNearMissTests, ScoringPointsTests, ModesLimitTimeTests, EconomyTests (GDD 225 example included).

## Edits outside the listed paths (needed, small)
- `Tuning/CoreTuning.swift`: four new fields (`scoringRules`, `modeRules`, `economy`, `progression`) and their loads. No other way to hand the full tuning to Simulation.
- `Driving/Simulation+Running.swift`: removed T-023 `makeResult(_:coins:)` (now in Modes); offence call is `makeResult(.offence)`.
- `DrivingKerbTests.swift` (T-023): the chain test now sets a live chain window and checks stretch = 0 at the contact tick (stretch correctly regrows afterwards); the end-of-road test runs in Free Roam (Time Trial now ends at the finish line). Intent unchanged.

## Choices where the spec was ambiguous
- Finish: front bumper (centre distance + length/2) reaches `routeLengthMetres`, not on a side road; Time Trial and Clean Licence end `.finished`, Shake the Tail `.madeIt` (no heat bonus yet: Shake the Tail scoring is a later task), Free Roam never finishes. `sectionFinishPoints` is paid once per run.
- Time cap compares final time (driven + penalties) with the summed caps of the run's sections. A section with no `medals.timeTrial` entry (test sections such as t1s1) has no cap and no medal rather than failing.
- Clean Licence also pays `cameraPassedLegallyPoints` on the legal-pass event; red-light, box, bus-lane and spotting bonuses wait for those rules.
- Medal Coins are paid by `Economy.apply`, not in `RunResult.coinsEarned` (the result shows the run payout only; use `Economy.medalCoins` to show the medal bonus).
- `Economy.apply` skips per-section bests for multi-section runs (no route-id key in the contract); quit runs change nothing. Ghost file untouched. The plausibility check is `RunPlausibility` in GameCore (see fix round 2); GameServices must reuse it before any leaderboard submit.
- The final-tick points are not added when a Clean Licence offence ends the run in the same tick (the run ends before scoring).

## Pending
- Opposing-traffic wiring (`TrafficRoadTags(opposing:)`) and the r1s1 oncoming-vehicle test: T-024b is not on main yet (`TrafficRoadTags` has no `opposing:`), so not done.

## Fix round 2 (security M1)
- `RunPlausibility.rejects`: a `.finished` or `.madeIt` run that fails `passes` (any number of sections, missing or invalid minimum fails closed). `Economy.apply` returns the save unchanged; `makeResult` gives no medal, 0 Coins, 0 XP. Short `.caught`, `.offence`, `.outOfTime` runs still pay.
- S1 done (every `medals.timeTrial` key needs a `minPhysicalSeconds` entry at load). S3 done (`seconds > 0`, final finite and >= driven).
- Follow-ups: S2 integer amount validation, S4 (T-031 calls `apply` once per `.ended`), S5 points bests/leaderboard limit, S6 designer may drop the 0.8 length factor, architect: `bestPoints` comment.

## Oncoming-traffic wiring (final item)

- `Simulation.init` now builds `TrafficRoadTags(roads:, opposing:)` from `RoadGraph.opposingRoads(of:)` for every road id, so oncoming traffic exists in a real run.
- New `DrivingR1S1OncomingTests` (real r1s1): oncoming cars exist on opposing roads and (within 60 m) head against the player (>95%); same seed gives the same run; opposing-carriageway cars stay within 650 m of the player (max seen about 570 m, vs 400 m spawn reach: bends/offset carriageways).
- T-024c last bullet (anchor does not jump to a crossing road): passes without changing TrafficAI.
- No pinned digest changed; all GameCore tests (108) and DrivingR1S1Tests pass unchanged.
- Finding for TrafficAI (not fixed, out of paths): in the same run a car sat on side road `sd4329745_1416558856_b` up to 1079 m from the player. Likely an oncoming car that followed a junction successor onto a side road and is never despawned (side roads have no frame). Needs a despawn rule for cars off the player and opposing roads.
