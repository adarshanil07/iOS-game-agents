# M2 balance check (playtester-balancer)

Owner: playtester-balancer. Build: main at 62fd94a. Headless GameCore bots; harness `Packages/GameCore/Tests/GameCoreTests/BalanceM2Sim.swift`
(runs only with `BALANCE_SIM=tt|drift|drift2|nm|merge|trace`, so the gate skips it). Raw data: `docs/reports/sim/M2-*.csv`, `M2-trace.txt`.
Nothing in `data/tuning` was edited; changes are listed as proposals.

## Proposed tuning changes (for game-designer)

1. `data/tuning/traffic.json` flowM2.deadLaneSpawnFraction 0.5 -> **0.75** (evidence in F4).
2. `data/tuning/world.json` stuck.maxSpeedMps 1.0 -> **1.5** (F1: the reset offer never fires for a car creeping at 1.0 m/s on a wall).
3. `data/tuning/modes.json` medals.timeTrial.r1s1 (bronze 215 / silver 185 / gold 165, cap 320): **hold, do not tighten**; no bot reached bronze (F2).
   Re-test after F1 is fixed. If still unreached by a bot at 1.3x limit pace, raise bronze to 235.
4. `data/tuning/scoring.json` driftM2: **no change yet**; no exploit found (F3). Revisit if a human can hold a 5 s+ drift.

## Findings

### F1. Wedge at r1s1 d 1227-1257 m (about (-890,-730)): car pinned at 1.0 m/s, points drained to 0, no reset offer (soft-lock for a bot, nasty for a player)
- Every bot above the speed limit scrapes the barrier here. Pace 1.55x: nippy 6/6 seeds and saunter 6/6 outOfTime. Fast 1.8x: 10/18 outOfTime. Weaver 1.4x on saunter/errand 12/12 outOfTime.
  Trace (pace, nippy, seed 777): scrape at t=60 s, d 1227, then v=1.0 m/s, surface asphalt/verge, points 101 -> 0 within 6 s (offRoadPointsPerSecond 20), unchanged until the 320 s cap.
- Why no reset offer: `PlayerDriver.monitor` tests `abs(speed) < stuck.maxSpeedMps` (1.0). The car sits at 1.0-1.1 m/s with throttle held, so `stuckSeconds` never accumulates. Saunter at 0.6 m/s did get `resetOffered`.
- Also a map/barrier question for gameplay-engineer: even the 22 m/s "limit" bot scrapes this bend (0.38 m/s at d 1227), so the barrier or the lane near it is tight.
- Proposed: `world.json stuck.maxSpeedMps` 1.5. Not a tuning-only fix for the wedge geometry: report to producer.

### F2. r1s1 Time Trial (M2 driving model, starter cars, bot): medals unreachable by the bots; completion is fine at the limit
Bots: AutopilotPort (lane-follow, brakes for cars ahead). 6 traffic seeds x 3 cars per bot, van seed 11. CSV `M2-tt.csv`.

| bot (x limit) | car | finished | median final s | medal |
|---|---|---|---|---|
| limit 1.0 | nippy / saunter / errand | 6/6 each | 253.6 / 277.8 / 256.5 | none (bronze 215) |
| pace 1.55 | errand | 6/6 | 269.8 | none |
| pace 1.55 | nippy, saunter | 0/6 | outOfTime (F1) | none |
| fast 1.8 | nippy | 2/6 | 245.2 | none |
| weaver 1.4 | nippy | 6/6 | 252.4 | none |

- Best finish in 72 runs: 244.3 s (hunter bot, errand) = 29 s over bronze. The bots are weak (they brake behind traffic and slow for bends at 0.55 g), so this does not prove bronze is impossible; it shows a driver at the limit is about 40 s short of bronze (215) and the pace needed (1.55x average) is beyond a lane-follower.
- Tickets: 1 in 72 runs. Crashes 0, wrecks 0 at the limit; traffic seed changes results little (same time to the second on many seeds), so traffic rarely touches a lane-following bot.
- Coins for a limit-speed finish: 563-602 per run (points 1640-2030). Economy cost tuning is a designer call; no runaway seen.
- Saunter at the limit has the longest hold in the run, 1.7 s at 3.8 km (merge); saunter finishes about 24 s slower than nippy at the same limit (acceleration through 40 mph zones).

### F3. Scoring bands: drift and near miss are small next to distance and speed bonus; no infinite drift chain found
- Baseline with no drift: 28 s flat-out on an empty road scores about 21 points/s (distance 0.1/m + speedBonus 10/s over 31.3 m/s + clean stretch), so a normal r1s1 finish is 1.6k-2.0k points.
- Drift: 648 closed-loop configurations (3 cars x standard/off assists x steer sign x gain x kick x throttle x steer bias, 28 s on a 16-lane empty road, `M2-drift2.csv`) plus 144 open-loop weave/pulse/hold patterns (`M2-drift.csv`).
  Longest scored drift 2.7 s; none reached 5 s; max drift points in 28 s = 210 (7.5/s); median 45; 261 of 648 scored nothing. Open loop (90 s) best 1.8 points/s.
  Standard assists pull rear slip back (avg slip 2-4.5 deg against the 10 deg entry), so a simple bot cannot hold a slide. Rule ceiling for reference: 30 x 2.0 x 1.5 = 90/s unchained, 450/s at the 5x chain cap. A donut at 15 m/s and 20 deg is 30 x 1 x 0.6 = 18/s.
  Anti-wiggle holds in these bots (a weave never banked more than 2 points/s). Risk left open: a human who can sustain a slide in a long bend with an active chain (up to 5x). Needs a human or a slip-controller bot to rule out.
- Near miss: bots rarely get any (0 in 72 weave/limit runs). A hunting bot that holds 2.3 m centre distance from adjacent-lane traffic got 0-2 per run (8 runs): 100-141 points each (mean 112, max 141), tiers 3 nearMiss, 1 close, 0 razor, chain max 2 (multiplier 1.25). Rule maximum for one pass is 50 x 2 x 2.5 x 2 = 500 base, x5 at full chain.
  At these rates near-miss points are about 5% of a run score, below distance and speed bonus. If GDD intent is "weaving is the score", it is not yet, but I cannot show that with these bots: needs a human playtest of an open stretch.

### F4. Traffic fair merge holds; recommend deadLaneSpawnFraction 0.75
Careful driver in the lane that ends (rt01 lane 0 -> rt14 lane 1), van 11, the 13 T-120 seeds plus 13 more (26 seeds per fraction), longest hold at 3.6-3.9 km, hard contact = any non-scrape or scrape over 1.5 m/s. `M2-merge.csv`, `M2-merge2.csv`.

| fraction | max hold s (seed) | mean s | seeds > 3.5 s | seeds > 4.5 s | seeds with hard contact |
|---|---|---|---|---|---|
| 0.0 | 4.82 (1406003) | 1.56 | 2 | 1 | 0 |
| 0.25 | 4.88 (12000) | 1.57 | 2 | 1 | 0 |
| 0.4 | 4.37 (11329) | 1.71 | 2 | 0 | 0 |
| 0.5 (shipped) | 3.72 (11500) | 1.46 | 1 | 0 | 0 |
| 0.6 | 5.13 (12288) | 1.40 | 3 | 1 | 1 |
| 0.7 | 3.35 (10000) | 1.22 | 0 | 0 | 0 |
| **0.75** | 3.35 (10000) | 1.16 | 0 | 0 | 0 |
| 0.8 | 3.35 (10000) | 1.16 | 0 | 0 | 0 |
| 0.9 | 4.62 (11000) | 1.18 | 1 | 1 | 0 |
| 1.0 | 5.32 (31337) | 1.75 | 5 | 2 | 1 |

- On the T-120 13 seeds the numbers match its sweep order (0.75 best); on 26 seeds 0.5 still passes the 4.5 s bound (max 3.72) but 0.7-0.8 is a flat best (max 3.35, mean 1.16-1.22, no hard contact, no seed over 3.5 s). 0.6 and 0.9 each fail one seed, so the curve is noisy: pick the middle of the plateau, 0.75, which gives about 0.3 s of margin each side.
- 0.0, 0.25, 0.6, 1.0 break the 4.5 s bound on at least one seed; do not use them.
- Fair merge holds at 0.5-0.8 for all 26 seeds: no hard contacts, no hold over 4.5 s.
- Caveat: only the rt14 to rt15 drop and only the careful bot; changing the fraction re-rolls traffic everywhere, so the pinned replay fixtures and the 777 known-issue scrape (1.6 m/s) must be re-checked after the change.

### F5. Soft-locks and stalls
- Besides F1: none. Over 72 TT runs the only sustained stalls (> 3 s below 1 m/s mid-run) were the F1 wedge (262 s at d 1257 on saunter; 263 s at d 1226 on nippy fast seed 4242). Start-line standstill is 0.3 s. Limit bot worst mid-run hold 1.7 s (merge). No wrong-way auto-resets, no wrecks, no `playerReset` in the TT sweep.
- Drift sweeps: zero resets in 792 runs; contacts occur only for aggressive steer (road edge) and never trap the car.

## Method notes and limits
- Bots are lane-following and conservative; "no medal" and "rare near miss" partly measure the bots. A skilled-human check is still needed for medal pace, weave scoring and long drifts.
- Time: TT sweep took 10 min wall (72 runs), merge sweeps 45 + 10 min at `nice -n 10`.
