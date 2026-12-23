# T-143 Hunter-sweep wreck (nippy, seed 90210, plain bot): traced

Repro: `Packages/GameCore/Tests/GameCoreTests/TrafficHunterWreckTraceTests.swift`, run with
`BALANCE_SIM=t143 swift test --package-path Packages/GameCore --filter TrafficHunterWreckTraceTests` (about 2 s; skipped otherwise).
It uses the `BalanceM2Sim.hunter` setup (r1s1, van seed 11, `BiasBot` factor 1.3, hunt 0) and asserts the wreck, so it will flip red if the cause is ever removed.

## What happens
- The "wreck" is a **barrier** contact, not a vehicle contact: `wreck barrier rel=24.8 m/s` at t=84.12 s, route d=1948 m (rt10 at 0 m), player lateral -5.12 m (left road edge is about -5.5 m, car half-width about 0.9 m).
- Traffic did nothing unusual. The only vehicle in range is #9 on rt09 lane 1 (centre lane), constant 21.6 m/s, indicator none, no lane change, the whole 5 s before impact. No vehicle ever cut in, so D-P21 fairness is not involved and the T-120b allowance 1.2 and stall rule are not implicated.

## Root cause: the player bot (AutopilotPort), not the game
1. rt08 has 5 lanes, rt09 and rt10 have 3 (lanes at lat -3.65, 0, +3.65). The bot arrives on rt08 at lateral +7.5, in a lane that is dropped at rt09.
2. The bot steers at a point 8 m ahead on the nearest lane (`AutopilotPort.input`), at 29 m/s that is 0.3 s of look-ahead. The 3.9 m correction to lane 2 overshoots: the car sweeps 7.6 -> -3.1 across the whole carriageway in 3.5 s (t=76 to 79.5), ending in the left lane (L0).
3. Vehicle #9 then sits in L1 about 10 m ahead. The bot's "brake if anything is within 2.4 m laterally ahead" check fires as its own weave brings it within about 2.4 m of that centre-lane car. The full brake plus a second 8 m look-ahead overshoot gives a weave of about 2.5 m (-4.65, -2.46, -4.96), and the last swing goes past the left edge into the barrier at 24.8 m/s (wreck threshold exceeded).
4. A human would not do any of this. Other seeds miss it because the vehicle sits elsewhere when the bot is oscillating; M3's traffic changes only shifted the RNG stream so seed 90210 now places #9 where the bot's weave is already on its limit. M2 (0 wrecks in 88) was luck of placement for the same bot behaviour.

## Verdict
Bot fault (short look-ahead, no speed-scaled steering, nearest-lane choice across a lane drop, braking on lateral proximity only). Not a game bug; no GameCore change proposed. Accepted risk: none for players.

Optional bot-only hardening if the balance sweep must show 0 wrecks: scale look-ahead with speed (`best + max(8, 0.6 * speed)`) in `AutopilotPort.input` (DrivingR1S1AutopilotTests.swift line ~41), which is a test-support change and would move other sim baselines, so I did not apply it.

Not verified by a no-traffic control run (the harness cannot remove traffic without changing the RNG stream); the evidence is the unchanged trajectory of #9 and the pre-traffic overshoot at t=76-79 s, when no vehicle was within 25 m.
