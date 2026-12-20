# T-073 Balance re-check after fair merging and new medals (playtester-balancer)

Branch task/T-073-balance (contains T-071 medal times 250 / 265 / 300, cap 420, and T-072 fair merging). No tuning file or product code was edited. Raw rows: `docs/reports/sim/T-073-r1s1.csv` (column `build` = before / after; `medalNewTimes` = medal from the final time against 250/265/300). Every crash with its cause: `docs/reports/sim/T-073-r1s1-contacts.csv`.

## Method
- Same sweep as T-070: casual, careful, quick, reckless x 8 traffic seeds (1406001, 1406002, 1406003, 777, 4242, 90210, 31337, 555); quick and reckless x 10 van seeds (non-speeders do not depend on the van seed, so 1 van); plus 24 first-run runs (careful, 8 seeds x 3 vans). New driver "skilled legal": exactly the limit (0.995 x limit, never above), 1.6 s headway, looks 70 m ahead and moves to a free adjacent lane when the car ahead is more than 1 m/s slower, never into a lane that does not continue on the next road. 208 + 160 runs after, same count before.
- Before = commit bf16ed7 (T-070 merge, old fair-merge-less traffic), After = T-073 branch. Both ran the same rebuilt harness (a new bot, not the T-070 code, which was not committed). So "before" numbers differ a little from T-070: careful median 277 s here against 275 s there. The medal column applies the NEW medal times to both builds, so the two builds are directly comparable. Harness was a throwaway test, removed from the tree.
- Bot limits as in T-070: no touch-control noise, no random braking. The quick bot adds +2 mph (rides the 57 mph tolerance).
- "Traffic-caused crash" = contact where the other car was behind the player, or beside it with an indicator or no clear cause (classed against the player's driver when unclear). "Stall" = player below 3 m/s for 4 s or more.

## Results: before against after (medals with the new times, gold 250, silver 265, bronze 300, cap 420)

| Driver (runs) | Build | Gold / silver / bronze / none | Final s p10 / p50 / p90 (best) | Crashes per run (traffic-caused / player-caused total) | Tickets per run | Coins min / mean / max | Runs with a stall > 4 s (events, longest) |
|---|---|---|---|---|---|---|---|
| casual (8) | before | 0 / 0 / 75% / 25% | 288 / 296 / 305 (288) | 0.25 (2 / 0) | 0 | 392 / 398 / 402 | 1 (1, 13 s) |
| casual (8) | after | 0 / 0 / 100% / 0 | 287 / 291 / 294 (287) | 0 (0 / 0) | 0 | 602 / 602 / 602 | 0 |
| careful (8) | before | 0 / 12% / 88% / 0 | 259 / 277 / 298 (259) | 0.38 (3 / 0) | 0 | 392 / 400 / 402 | 7 (9, 21 s) |
| careful (8) | after | 0 / 62% / 38% / 0 | 258 / 265 / 267 (258) | 0 (0 / 0) | 0 | 602 / 602 / 602 | 4 (4, 4.8 s) |
| careful first run (24) | before | 0 / 75% / 25% / 0 | 251 / 258 / 286 (251) | 0.12 (3 / 0) | 0 | 392 / 397 / 402 | 6 (6, 11 s) |
| careful first run (24) | after | 0 / 100% / 0 / 0 | 251 / 259 / 264 (251) | 0 (0 / 0) | 0 | 602 / 602 / 602 | 0 |
| skilled legal (8) | before | 0 / 50% / 50% / 0 | 252 / 265 / 284 (252) | 0.25 (2 contacts at 3.8 km, both traffic-caused) | 0 | 392 / 400 / 402 | 6 (6, 14 s) |
| skilled legal (8) | after | 0 / 100% / 0 / 0 | 252 / 257 / 259 (252) | 0 (0 / 0) | 0 | 592 / 601 / 602 | 0 |
| quick (80) | before | 12% / 22% / 65% / 0 | 247 / 266 / 270 (242) | 0 | 0.70 | 292 / 327 / 402 | 60 runs (70, 27 s) |
| quick (80) | after | 55% / 38% / 8% / 0 | 240 / 248 / 262 (235) | 0 | 0.65 | 502 / 537 / 602 | 20 runs (20, 5 s) |
| reckless (80) | before | 38% / 12% / 38% / 12% (out of time) | 226 / 260 / 305 (221) | 0.62 (50 / 10), 10 wrecks (player-caused ones were 10 hits on a stopped car at 4.05 km) | 0.60 | 295 / 354 / 438 | 60 runs (100, 22 s) |
| reckless (80) | after | 100% / 0 / 0 / 0 | 231 / 237 / 242 (226) | 0 (0 / 0), 0 wrecks | 0.55 | 506 / 563 / 633 | 50 runs (60, 9 s) |

Medal shares for quick and reckless are shares of 80 runs (8 traffic seeds x 10 van seeds), ticket time included.

Totals after: 368 runs, 0 contacts of any kind (0 scrapes, 0 crashes, 0 wrecks), 0 resets, 0 out-of-time, 0 runs without an end. Before: 70 contacts (60 crashes by reckless, 5 by careful, 2 by casual, 2 by skilled; the "player-caused" ones were all reckless). Penalties after: tickets only. Coins: a clean run pays exactly 602 whatever the speed; only tickets lower it (100 Coins each).

Where the trouble was and is: before, stalls over 4 s sat at 3.70 to 3.83 km in 8 of 8 careful seeds (longest 21 s). After they sit at 3.78 to 3.80 km only (none anywhere else on the route, none at 1.75 km, none at the signals, none at the start roundabout), 4 to 9 s long.

## Pinned seed 1406001, driver by driver (final seconds)
| Driver | Before | After |
|---|---|---|
| casual | 296.1 (1 crash) | 287.0 |
| careful | 271.9 (8 s stall at 3790 m) | 260.5 (4.2 s dip at 3789 m) |
| skilled legal | 263.4 (11 s stall) | 251.7 (best of 3 skilled variants, 253.0 and 254.2 in the others) |
| quick | n/a | 263.9 (silver, van 13, no ticket) |
| careful with no traffic at all | | 245.05 |
| skilled with no traffic at all | | 245.7 |

## Can a driver who keeps to the limits win gold on seed 1406001?
Not in this simulation, and probably not by a human either. Evidence:
- Best legal run on 1406001: 251.65 s (skilled, 4 lane changes, 0 contacts). Gold is 250. Three skilled variants gave 251.7, 253.0 and 254.2.
- The floor with an empty road is 245.05 s (careful) or 245.7 s (skilled): the 242.6 s limit time plus about 2.8 s for the standing start. That leaves 4.95 s of slack for the whole of the traffic, and a legal driver loses at least 6.6 s to it on this seed (queues behind 19.6 m/s cars at 2.0 to 2.5 km and 4.2 to 4.7 km, and the 3.8 km merge). A human is slower than the bot on the start and the roundabouts.
- Gold is still reachable on other seeds: skilled v1 (no "never into the ending lane" rule) did 246.7 s on 31337 and 247.6 on 90210. And a speeder gets gold on every seed (reckless 100%, quick 55%).
So today gold means speeding. T-071's own rule ("no medal needs speeding") holds on paper (250 > 245) and fails on the pinned seed in practice.

### Proposed numbers (`data/tuning/modes.json`, `medals.timeTrial.r1s1`, and the formula keys)
| Key | Now | Proposed | Why |
|---|---|---|---|
| goldFactorOfLimitTime / r1s1 gold | 1.03 / 250 | 1.05 / 255 | skilled 251.7 to 254.2 on the pinned seed gets it with 1 to 3 s to spare; careful (260.5) does not; keeps gold a chase |
| silverFactorOfLimitTime / silver | 1.09 / 265 | 1.11 / 270 | careful after-build 257.5 to 267.3 (3 of 8 seeds are over 265 today); makes every careful run silver |
| bronzeFactorOfLimitTime / bronze | 1.23 / 300 | 1.27 / 310 (optional) | casual is 287 to 294, a 6 to 13 s margin that one or two crashes (3 s each) eat; the first-try target is 60% bronze |
| timeCapFactorOfBronze / timeCap | 1.4 / 420 | 1.4 / 435 (follows bronze 310) | rule |
Effect (bot data): careful gold 0 / silver 100% (was 62%), skilled gold 3 of 8 seeds incl. pinned, quick still mostly gold (about 80%), reckless 100% gold. If the designer wants speeding to stop being the gold route, raise `scoring.json: penalties.ticketTimePenaltySeconds` 5 to 15 (reckless median 237 + 0.55 x 10 = 243 still gold, so this alone does not fix it): the real lever is that reckless drives 1.6 x limit with 0 crashes now. Needs a design decision.

## Verifying the engineer's claim (careful driver, 0 traffic-caused crashes, 0 stalls near 3.8 km)
- Crashes: confirmed. 8 traffic seeds plus 24 first-run runs of the careful driver, and all other drivers: 0 contacts of any kind after (before: 3 traffic-caused and 5 side/unclear in the careful runs).
- Stalls: not confirmed as stated. Four of the 8 careful seeds have one dip below 3 m/s lasting 4.0 to 4.8 s at 3778 to 3791 m (1406001 at 3789 m, 4.2 s; 1406003 at 3781 m, 5 s; 555 at 3791 m, 5 s; 90210 at 3778 m, 4 s). Before the fix: 9 events, up to 21 s. There is nothing longer than 5 s for the careful driver and the player is never stopped dead, so the stall is a 4 to 5 s crawl, not a block. Quick and reckless bots following at 0.5 to 1.2 s headway see up to 9 s there. The first-run (x0.6 traffic) careful runs have none.

## Findings and grades
| # | Grade | Finding | Change |
|---|---|---|---|
| A1 | should (design) | Legal driver cannot get gold on the pinned seed (best 251.7 against 250; floor 245); only speeders reach gold (reckless 100%, quick 55%) | gold 255, silver 270, bronze 310, cap 435 (table above); the designer decides whether speeding should be the gold route |
| A2 | should | Residual 4 to 9 s slow-down at 3.78 to 3.80 km (lane drop to the A406 roundabout): 4 of 8 careful seeds, 50 to 60% of speeder runs. No crash, no block | engineering: ending-lane cars still hold the through-lane flow for a few seconds; try `traffic.json laneChange.minGapBehindMetres` 12 to 10 and re-run this sweep. Not blocking |
| A3 | should | The clean-run payout is flat: every non-speeder gets exactly 602 Coins and 2028 points whatever the time; only tickets differ. Reckless earns the most (563 mean, max 633) | later: add a time or speed component to `economy.json runPayout`, or accept it for the slice |
| A4 | should | Reckless 1.6 x limit is now the best strategy by 28 s (median 237 against careful 265), with 0 crashes and only 0.55 tickets (5 s each) per run. T-070 F5 is now unfixed by a crash penalty because no crash happens; the ticket is the only cost | `scoring.json penalties.ticketTimePenaltySeconds` 5 to 15 and more cameras or vans on the long straights; design decision |
| A5 | later | Run length still 4:10 to 4:50 against the GDD 2 to 3 minutes (T-070 F3, open) | designer, GDD section 1 |
| A6 | later | The 3.8 km lane choice swings a legal driver by 7 to 10 s (ending lane crawl against through lane); a good lane choice is the main skill left | none; good for leaderboard skill, but a short lane hint (sign) would help new players |
| - | no finding | Soft-locks, wrecks, resets, out-of-time, no-end runs: 0 of 368. No trouble spot besides 3.8 km (none at 1.75 km, signals, start roundabout, 4.05 km, where reckless crashed before) | |
Must fix before internal testers: none. T-070 F1 (medals reachable) and F2 (crashes at the lane drop) are fixed: careful goes from 0% to 100% medals, traffic-caused crashes 3 to 0, Coins 400 to 602 per run.

## Caveats
- Bots are not humans: no touch-control noise or hesitation; human times will be slower and more varied (supports bronze 310). The skilled bot is a mediocre lane chooser; a sharp human could beat 251.7 by a few seconds, but not by 5 s beyond the 245 s empty-road floor.
- Debug build, deterministic for a given driver, traffic seed and van seed. The throwaway harness is removed from the tree; the method above is enough to rebuild it.
