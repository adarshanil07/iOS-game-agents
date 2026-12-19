# T-035 Save limits in tuning; T-033 review shoulds; tutorial van step
owner: game-designer · 2026-12-19

## Base warning (read first)
This worktree started at dd3b4f2, which is behind main (no T-029, T-033 content). `enforcement.json`, `modes.json` and `docs/GDD.md` were therefore rewritten from **main's current working copy** plus the T-035 changes. Merge these three by copying the files over main (or rebase this branch onto main first), not by a 3-way merge from dd3b4f2, which would conflict. `economy.json`, `progression.json`, `feel.json`, `tutorial.json` and the T-007 report were identical to main (same line counts, same content read) and were edited in place.

## Changes
| File | Change |
|---|---|
| `data/tuning/economy.json` | New `saveLimits.maxCoins` = 1e12 with `_rule` and `_derivation`. |
| `data/tuning/progression.json` | New `saveLimits.maxXP` = 1e12 with `_rule` and `_derivation`. |
| `data/tuning/modes.json` | New `saveLimits`: `formula` (fastest car 70 m/s, engine x1.15, boost x1.25, ceiling 110 m/s, length factor 0.8) and `minPhysicalSeconds` per section and full route: r1s1 38, r1s2 29, r2s1 16, r2s2 26, r2s3 24, r3s1 38, r4s1 45, r1 67, r2 66, r3 38, r4 45. |
| `data/tuning/enforcement.json` | `mobileVan.modes` = [cleanLicence, timeTrial] + `_modesNote` (timeTrial only on `timeTrialSections`); new `mobileVan.sideRoadMouth` (`noseIntoSideRoadMetres` 10, `bodyAngleFromSideRoadAxisDegrees` 30, rule); `_seedNote` points to tutorial.json. |
| `data/tuning/tutorial.json` | `firstRun.mobileVanCandidateId` = "r1s1_van1" + note; step `camera` trigger renamed `playerCarriagewayCameraAheadWithinMetres` with `_triggerNote` (enforcesPlayerRoute true only; fires at 630 m on the first run). No code referenced the old key (grep). |
| `data/tuning/feel.json` | New `placeholderSynthMix` block: engine `pitchRangeCents` 1200, `volumeAtRest` 0.3, `volumeGainAtFullSpeed` 0.5; wind `volumeAtRest` 0.2, `volumeGainAtFullSpeed` 0.6, `onlyAtHighSpeed` true; formula matches FeelPlayer/SynthFeelAudio. |
| `docs/GDD.md` | v2.3. 3b step 4 trigger and first-run lock; 4.6 van bullet names `mobileVan.modes`; 4.6.1 "Where" split into verge and side-road mouth (van4 geometry, reconciles the level-file wording); section 5 "Physically possible times"; section 7 "Save limits"; section 8 placeholder mix; 9.1 item 10 and 9.2 row; D-37 to D-40. |
| `docs/reports/T-007-game-designer.md` | `so_i_r1_02` = Turkish-style takeaway. |

## Needs from others
1. **Architect / platform-ui-engineer:** `SaveLimits.minimumSeconds` is one `Double`; security requires per-section minimums. It needs a map keyed by section/route id (from `modes.json: saveLimits.minPhysicalSeconds`), failing closed when an id is missing. Ints for caps: 1e12 fits `Int` (64-bit) and is exact in JSON.
2. **platform-ui-engineer (T-031):** read `feel.json: placeholderSynthMix` instead of the literals in `SynthFeelAudio.updateContinuous`.
3. **gameplay-engineer:** tutorial step 4 key is `playerCarriagewayCameraAheadWithinMetres`; first run uses `tutorial.json: firstRun.mobileVanCandidateId` (test it equals the level file's `firstRunCandidateId`). Van4 pose from `enforcement.json: mobileVan.sideRoadMouth`.
4. **QA:** test that `speedCeilingMps` >= fastest car top speed x engine upgrade x boost from cars.json/boost.json.
5. Producer: lint the 6 JSON files (`python3 -m json.tool`); I have no terminal.
