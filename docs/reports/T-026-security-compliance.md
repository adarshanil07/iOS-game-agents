# T-026 security re-check after fix round 1 (security-compliance)

SECURITY T-026: **block** (one must, small fix). Reviewed at ab4c016 by reading only; no build or tests run.
My first-round report is not in the repo or its git history, so I worked from the producer's summary of it.

## Must

**M1. An implausible finished run still pays Coins and XP, and its result still carries a medal.**
- The stored-progress half of the original must is fixed: `Economy.apply` (Economy.swift:53) checks `RunPlausibility` before it stores a best time, best points or a medal, and before it adds medal Coins.
- Payout is outside that check. Economy.swift:52 takes `coinsEarned`, and lines 71-72 add Coins and XP whatever the check says. This is deliberate (doc comment, line 45-46), and EconomyTests.swift:116 asserts that a 37 s r1s1 finish pays 500 Coins. The full-route path (more than one section) never calls the check at all.
- `Simulation.makeResult` (Simulation+Result.swift:17-26) does not check either. An impossible finish therefore returns `medal: .gold` and a payout. The results screen (Screens.swift:149-151) shows that medal and FeelTuning.swift:132 plays its sound, although the save does not store it.
- Impact: low today, since it needs a modified app or a simulation bug such as a forward jump. But Coins are also sold, and any later code that reads `RunResult.medal` would trust it.

Change (gameplay-engineer):
1. Add one helper beside `passes`: a run is rejected when its outcome is `.finished` or `.madeIt` and `passes` is false.
2. `Economy.apply`: if rejected, return `save` unchanged, before any payout and for any number of sections.
3. `makeResult`: if rejected, set `medal: nil`, `coinsEarned: 0`, `xpEarned: 0`, so the screen agrees with the save.
4. Do **not** zero the payout of `.caught`, `.offence` or `.outOfTime` runs for being short. They can honestly end in seconds.
5. Tests: change EconomyTests.swift:116 to expect an unchanged save; add a two-section run below the summed minimum (unchanged save); add a simulated finish below the minimum through `makeResult` (no medal, 0 Coins, 0 XP); add a short `.offence` run that still gets its payout. Tests that finish on the fake section `t1s1` need a `minPhysicalSeconds` entry, as EconomyTests.swift:164 already does.

## Checks asked for

| Check | Result |
|---|---|
| 1. No reward on any path | **Fail.** Stored best and medal, and medal Coins: pass, tested for a single section. Coins, XP and `RunResult.medal`: fail (M1). |
| 2. Physical bound | **Pass.** Fastest car 70 x engine 1.15 x boost 1.25 = 100.6 m/s, under the 110 m/s ceiling; I recomputed all seven section values from the lengths listed in modes.json and they match. It uses driven time, so penalties cannot help. |
| 2. Fails closed | **Pass.** A missing section or non-finite value is refused at run time; zero, negative or non-finite values fail `CoreTuning.load`. A missing section does not fail the load (S1). |
| 3. Overflow, negatives | **Pass for shipped data.** `safeFloor` cannot trap, negative fines and time penalties are ignored, totals are clamped. Integer amounts are not validated (S2). |
| 3. Repeated rewards | **Pass for medals** (only tiers above the held one pay). `apply` has no run id, so calling it twice with one result pays the run twice (S4). |

## Should (not blocking)

- **S1** GDD 5 and modes.json say a section missing from `minPhysicalSeconds` must fail the tuning load. Check in `validatePayoutAndScoring` that every `medals.timeTrial` key has a minimum. Once M1 is fixed, a missing entry would otherwise cost honest players their payout.
- **S2** Validate the integer amounts too: `finishCoinBonus`, medal Coins, finishing XP, `maxCoins` and `maxXP` should be >= 0 with a sane upper limit.
- **S3** In `passes`, also require `seconds > 0`, and `finalSeconds` finite and >= `drivenSeconds`. `apply` is public, and a `ModeRules` loaded on its own skips the load validation.
- **S4** T-031: call `Economy.apply` exactly once per `.ended` event, with a test.
- **S5** The minimum is a finish time but also gates points bests and medals of runs that end early. An honest Shake the Tail run caught in under 38 s on r1s1 gets no best points. Points have no plausibility limit of their own; add one before any points leaderboard ships.
- **S6** The bound is loose by design (38 s, against about 53 s at 100.6 m/s on r1s1). It catches impossible runs, not every cheated one. r1s1's length is now verified, so the game-designer could drop its 0.8 length factor (48 s).
- **S7** The engineer report still says "minPhysicalSeconds checks stay in GameServices" (line 19) and does not describe fix round 1. Update it.

## Wording for the architect (`SectionBest.bestPoints`, SaveGame.swift:39)

```swift
/// Best points for points modes; nil for Time Trial. Display only: never submit or back-fill it to a
/// leaderboard, and never grant Coins, XP, medals or achievements from it. Leaderboard scores come only from the
/// `RunResult` of a run that just finished in this session and passed `RunPlausibility` (docs/SECURITY.md).
```

## Risks for the user
No new legal, privacy or licensing issue: this change adds no assets, SDKs, networking or data collection.

# Round 2 (security-compliance, reviewed at 3e7b7ce)

SECURITY T-026: **approve**. M1 is closed. Reviewed by reading only; I ran no build or tests, so the gate result is the producer's to confirm.

| Reward path | Result | Test (EconomyTests.swift) |
|---|---|---|
| `Economy.apply`, one section | Rejected before any change; save returned unchanged (line 51) | `a_finished_run_below_the_physical_minimum_leaves_the_save_unchanged` |
| `Economy.apply`, several sections | Same guard, summed minimum | `a_two_section_finish_below_the_summed_minimum_leaves_the_save_unchanged` (also proves exactly the minimum still pays) |
| `makeResult`: medal, Coins, XP | All cleared; it is the only place in the app code that builds a run's result | `a_simulated_finish_below_the_minimum_has_no_medal_coins_or_xp` (would earn gold without the fix) |
| Short honest `.offence` run | Still paid | `a_short_offence_run_still_gets_its_payout` |

- **Fails closed: pass.** A missing section, an empty section list, a zero or non-finite minimum, a non-finite or zero driven time, and a final time below driven time all fail `passes`, so a claimed finish is rejected. A time-trial section with no minimum now fails the tuning load (S1). All seven shipped sections have one.
- **Nothing new opened: pass.** The change only removes rewards. Negative penalties are ignored in `makeResult`, so an honest final time is never below driven time. The two edited tests in ScoringPointsTests only give the fake section a minimum; their assertions are unchanged.
- S1, S3 and S7 are done.

## Still open (not blocking)
- S2, S4, S5 and S6 stand as written above. S4 belongs in the T-031 acceptance list.
- **S8** No test covers a rejected `.madeIt` finish. The code handles it in the same condition as `.finished`; add a one-line test when Shake the Tail is built.
- **S9** A rejected result keeps its `points`, and a short `.caught` or `.outOfTime` Shake the Tail result can still carry a medal that `apply` does not store. Any leaderboard or achievement code must call `RunPlausibility.passes` itself, not trust `medal` or `points`.
