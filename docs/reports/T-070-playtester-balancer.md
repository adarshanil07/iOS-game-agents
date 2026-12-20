# T-070 Balance pass, r1s1 Time Trial slice (playtester-balancer)

Branch task/T-070-balance, base e48d703. No tuning file was edited; all changes below are proposals for the game-designer.

## Method
- Headless GameCore, `Simulation` driven by a bot (route-following port of the `AutopilotPort` in `DrivingR1S1AutopilotTests.swift`, plus a proportional car-following brake and red-light stops). Nippy, Time Trial, unranked, `firstRun: false`, full traffic density.
- 4 driver types, 8 traffic seeds (pinned 1406001, 1406002, 1406003, 777, 4242, 90210, 31337, 555) x 10 van seeds = 320 runs, plus 24 first-run runs (careful driver, density x0.6, van fixed at r1s1_van1). 344 runs total. Raw rows: `docs/reports/sim/T-070-r1s1.csv`. One traced run of the pinned seed at the 3.8 km lane drop: `docs/reports/sim/T-070-r1s1-lanedrop-trace.txt`.
- Drivers (cruise = limit x factor; limit is 50 mph almost everywhere, 40 mph on 230 to 760 m; speeding offence above 57 mph):

| Driver | Cruise | Car-following | Meaning |
|---|---|---|---|
| casual | 0.85 x limit | 2.0 s headway | slow normal player |
| careful | 1.00 x limit | 1.8 s | "careful at the limit", legal, no tickets |
| quick | 1.10 x limit + 2 mph | 1.2 s | rides the ticket tolerance |
| reckless | 1.6 x limit (cap 40 m/s) | 0.5 s, 2 m gap | ignores everything |

- Bot limits: the bot stays in the lane nearest the car and never changes lane early, never overtakes. A human can do both, so bot crash counts at lane drops are an upper bound for humans, but not for the pinned-seed fault in finding 2, which is traffic-caused.
- Van seed only changes the van spot, so it moves tickets for speeders only. Non-speeding drivers give identical rows across van seeds (effective n for careful and casual is 8 traffic seeds, not 80).
- The harness was a throwaway test (not committed); a copy of the code is not in the repo.

## Results

| Driver | Finish | Driven time p10 / p50 / p90 (s) | Best final (s) | Medal (bronze 220) | Crashes/run | Wrecks | Tickets/run | Coins/run (min-mean-max) | Points |
|---|---|---|---|---|---|---|---|---|---|
| casual | 70/80 (10 "Out of time") | 286 / 288 / 301 | 286 | 0 | 0.25 | 0 | 0 | 127-366-402 | 1921 |
| careful | 80/80 | 256 / 275 / 288 | 255 | 0 | 0.25 | 0 | 0 | 392-398-403 | 1991 |
| quick | 80/80 | 234 / 254 / 263 | 234 | 0 | 0 | 0 | 0.76 | 282-320-413 | 1967 |
| reckless | 80/80 | 228 / 245 / 265 | 228 | 0 | 0.38 | 0 | 0.61 | 304-358-437 | 2199 |
| careful, first run (x0.6 traffic, van 930 m) | 24/24 | 247 / 256 / 269 | 247 | 0 | 0 | 0 | 0 | 372-397-412 | 1974 |

Gold/silver/bronze/cap today: 155 / 180 / 220 / 310 s. The demo driver (4:33.77 = 273.8 s) matches the careful bot median (275 s).
No wreck, no reset, no time-out, no run that fails to end in any of 344 runs. Penalties seen: 3 s crashes and 5 s tickets only.

## Findings

### F1. No medal is reachable, bronze included. MUST FIX (before testers)
- 0 medals in 344 runs. Fastest run of any driver: 228 s (reckless, seed 4242), still 8 s over bronze. The careful median is 275 s, 55 s over bronze, 120 s over gold.
- Cause: the medal times come from average speeds of 24/29/34 m/s (54/65/76 mph) but r1s1 is a 50 mph road (40 mph for 530 m). Driving the whole 5.29 km at exactly 50 mph takes 236.7 s with no stops, no accel, no red lights, so bronze (220 s) needs >= 54 mph average, i.e. sitting on the ticket tolerance (57 mph) for the entire run, and gold (155 s) needs 76 mph average and is impossible even with the 44 m/s car top speed once signals and traffic are counted. The GDD note "re-derive once lengths are verified" fixed the length but kept the speed assumptions.
- GDD target (section 5): first try 60% bronze or better, 5th attempt 70% silver, 15% gold. Today it is 0% / 0% / 0%. Also the first-time medal Coins (500/1000/2500) can never be earned, so the Coin economy of the slice is only the run payout.
- Proposal `data/tuning/modes.json: medals.timeTrial.r1s1`, from the bot distribution (traffic variance alone moves a driver by 20 to 33 s between seeds, so thresholds need that margin):

| Key | Now | Proposed | Why |
|---|---|---|---|
| gold | 155 | 235 | about the 10th percentile of quick/reckless (234/228); needs a clean, near-limit run on a good traffic pattern |
| silver | 180 | 262 | quick-driver median incl. a ticket (255 final); careful best seeds (256 to 268) reach it |
| bronze | 220 | 300 | casual median 288, so a normal first try with one crash (+3 s) still lands it; careful median 275 clears it with 25 s spare |
| timeCap | 310 | 420 | rule `timeCapFactorOfBronze` 1.4 x 300; 10 of 80 casual runs (seed 777, F2) already hit 310 today |

  Expected effect: careful 100% bronze, about 25% silver (2 of 8 seeds under 262), quick 70% silver, reckless/quick best seeds gold on 1 of 8 seeds. Matches the GDD targets roughly (first try bronze for a normal player; gold is a chase). Also change `timeTrialFormula` averages to about 22.5 / 20.2 / 17.6 m/s (gold/silver/bronze) so other sections derive from the speed limit, not an assumed 34 m/s. The medal rule should preferably be anchored on the Clean Licence `limitTime` (242.6 s at exact limits): gold about 0.97x, silver 1.08x, bronze 1.24x of it.

### F2. Lane drop at about 3.8 km (rt14 3 lanes to rt15 2 lanes, just before the A406 roundabout): traffic stalls and crashes into the player through no fault of the player. MUST FIX
- 189 of 344 runs (55%) have the player below 3 m/s for 4 s or more at 3775 to 3800 m; 279 events, mean 10.7 s, max 26 s. No stuck event anywhere else on the route.
- Pinned seed 1406001, careful bot, all 10 van seeds, identical: two crashes (+6 s) at 3817 m (crash with v335, contact relative speed 8.7 m/s) and 3833 m (v346, 10.7 m/s). Seed 777 casual bot, all 10 vans: same two crashes, then "Out of time" at 310 s (final 304 + 6). Trace (`T-070-r1s1-lanedrop-trace.txt`): the player is in the ending middle lane (rt14 lane 1) in a slow queue at 9 m/s. Traffic in the outside lane (rt14 lane 2, 21.6 m/s) changes into rt15 lane 1 across the player's side (v335, hazard lights), stops dead at 0.0 m/s after the contact, and the next car (v346, 21.8 m/s, no braking before impact) rear-ends the now stationary player. Both contacts are traffic-caused; a human following the queue would be hit the same way.
- Why the queue: ending-lane cars (v18, v104, v315) crawl at 0.5 to 2 m/s with the left indicator on for 10 to 25 s because the through-lane traffic at 18 to 23 m/s never leaves a gap (`laneChange.minGapAheadMetres 15`, `minGapBehindMetres 12`, with no courtesy yielding), and the player queued behind them. The queue also forms for the player in the through lanes less often (careful bot chose lane 1 only because it was nearest).
- Impact: the pinned leaderboard/medal seed is the worst case: careful 284.8 s final against 255.7 s on seed 1406002 (+29 s).
- Proposals. Code (gameplay-engineer, GameCore traffic): through-lane cars yield to an indicating ending-lane car (or the merge finishes by a cut-off distance, then the ending lane is closed to traffic), traffic must brake for a stopped car after a contact (v346). Tuning for now (traffic.json): `laneChange.minGapBehindMetres` 12 -> 8 and `minGapAheadMetres` 15 -> 10 lets ending-lane cars merge into 18 m/s flow sooner (not tested; sim after the change), and `densityVehiclesPerLaneKm.trunk` 14 -> 10 reduces the pressure on both lane drops. Test: rerun this sweep; target is no stuck event above 4 s and zero crashes on the pinned seed for the careful bot.

### F3. Run length: 4:35 for a legal driver against a GDD target of 2 to 3 minutes. SHOULD (design decision)
- r1s1 is 5.29 km on a 50 mph limit: even a perfect legal run is 237 s. GDD 1 says a run is about 2 to 3 minutes; the real run is 4:15 to 5:00 for everyone except fast speeders. The tutorial steps assume about 45 s to the van, which holds (careful first run reaches 930 m at about 42 s).
- Options for the designer: accept 4 to 5 minutes for the slice (update GDD section 1), or add a mid-section end. No tuning key fixes it. First-run (x0.6 traffic) is about 19 s faster than normal (256 vs 275 s), good.

### F4. Traffic luck dominates the time more than driving skill. SHOULD
- Same driver, 8 traffic seeds: careful driven time 255.7 to 288.4 (spread 33 s), quick 234 to 263 (29 s), reckless 228 to 265 (37 s); casual 286 to 304. The spread between careful and quick (about 20 s) is smaller than the spread between traffic seeds. Slow trucks and the F2 queue explain part of it. For a fixed-seed leaderboard this is acceptable (everyone has the same traffic); it makes the medal bands of F1 wide. Gold can not be reached unless the pinned seed 1406001 is "good": today 1406001 is the second slowest of the eight for careful (278.8 driven) and slow for casual (300.5).
- Suggest the designer considers pinning r1s1 to a faster seed (for example 4242 or 90210, both about 235 s quick) after F2 is fixed. Changing the seed means editing `modes.json: seeds.trafficSeedBySection.r1s1` and the level file together.

### F5. Crashes are too cheap for the reckless line. SHOULD
- Reckless (1.6 x limit, 0.5 s headway) is the fastest strategy: median 245 s final against careful 275 s, in spite of 0.38 crashes (+3 s) and 0.61 tickets (+5 s) per run. All 30 crashes by the reckless bot were the player hitting a car ahead at 16 to 19 m/s relative speed (3817 to 4053 m); no wreck (relative speed never reached `wreckMinRelativeSpeedMps`), so a rear-end at 19 m/s costs 3 s and a speed loss.
- Proposal `scoring.json: penalties.crashTimePenaltySeconds` 3 -> 6 (reckless then 249 -> about 252 median final, still ahead of careful: the lesson is that risk is worth it only on a clear road; with medals fixed this stays tolerable). Not urgent. Keep `ticketTimePenaltySeconds` at 5 (a quick driver pays 0.76 tickets x 5 s = 3.8 s plus 100 Coins for a 20 s gain, still profitable; consider 8 s). Revisit after human playtests.
- Speeding is a lottery by van spot: quick driver tickets per run range from 0.125 (van seed 55446) to 1.0 (7932, 47527, 63365) because the spot of the one van decides whether the player passes it above 57 mph. This is by design (hidden van). LATER.

### F6. Coins per run about 400 against the economy target 600. SHOULD
- Clean run: 1930 to 2030 points (almost all from distance), 392 to 403 Coins (200 finish bonus + 0.1 x points). `economy.json: runPayout.targetCoinsPerTypicalRun` is 600. Near-miss/speed points add little (reckless 2199 points, 437 Coins max). A ticket costs 100 Coins (25% of a run); out of time pays about 127 to 200.
- Proposal: `runPayout.finishCoinBonus` 200 -> 400 gives about 600 per clean run; or `coinsPerPoint` 0.1 -> 0.2 gives 600 too but rewards risky play (reckless 650+). Prefer the finish bonus. First-time medals (500/1000/2500) then are a one-off worth 1 to 4 runs, which fits once F1 is fixed. Starter car price not checked in this pass (not part of the slice).

### F7. Ending lanes at 1.75 km and the start roundabout: no problem found. LATER
- 1.75 km (rt08 5 lanes to rt09 3 lanes): in 344 runs, 0 stuck events, 0 contacts between 1700 and 1800 m. The 5 lane to 3 lane taper is not an issue.
- The only contacts of any kind (all 70 crashes) are in 3800 to 4100 m: 60 at 3800 to 3899 (the F2 lane drop: casual, careful and reckless bots; quick had none) and 10 at 4053 m (reckless, player hit a stopped car ahead after the merge). No contacts at Charlie Brown's Roundabout start, the two signals on rt08 (1.5 to 1.6 km) or the rt16/rt18 signals (0 red-light penalties are not modelled; red lights are not an offence in the slice, bots stopped at them).
- The A406 roundabout junction (`j12091914708`) lies next to the rt15 start; the F2 queue forms just before it. I did not model the player driving round it separately.

### F8. Soft-locks and recovery. No finding
- 0 runs without an end in 420 s, 0 wrecks, 0 resets, 0 wrong-way prompts triggered (one bot-induced case would show as a reset penalty). The longest standstill is 26 s and it recovers by itself. First-run density x0.6 is clean (0 crashes in 24 runs, 8 traffic seeds).

## Summary of grades

| # | Grade | Finding | Change |
|---|---|---|---|
| F1 | must fix | no medal reachable, 0 of 344 runs | modes.json medals.timeTrial.r1s1 235 / 262 / 300, cap 420 |
| F2 | must fix | lane drop 3.8 km: 55% of runs stall, pinned seed gives 2 traffic-caused crashes | engineering fix in traffic merge, plus traffic.json laneChange gaps and trunk density |
| F3 | should | run length 4:35 vs 2 to 3 min target | designer decision, GDD section 1 |
| F4 | should | traffic seed spread 30 s; pinned seed is slow | consider pinning a faster seed after F2 |
| F5 | should | reckless is the fastest strategy | scoring.json crash penalty 3 -> 6 |
| F6 | should | 400 Coins per run vs 600 target | economy.json finishCoinBonus 200 -> 400 |
| F7 | later | 1.75 km lanes, start roundabout clean | none |

## Caveats
- Bots are not humans: they never change lane voluntarily, brake late or early at random and have no touch-control noise. Human times will be slower and noisier, which supports the bronze at 300 s.
- Debug-build runs; wall time per run is not representative. Results are deterministic for a given driver, traffic seed and van seed (the three first-run van seeds gave identical rows).
- Re-run the sweep after F1 and F2 changes land (about 10 minutes at 6 cores).
