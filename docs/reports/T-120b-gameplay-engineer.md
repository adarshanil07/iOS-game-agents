# T-120b Traffic measured items (gameplay-engineer)

- Sideways allowance: set to 1.2 (`bendAllowanceFactor`). With 1.2 the fair-merge suite (0.5 sweep max hold 3.33 s), TrafficSidewaysCapR1S1 (cap fires 0 times, seeds 1-3), TrafficSidewaysLimit and the r1s1 overlap/stall test (seeds 1-6) all pass. 1.5 was a stopgap; no cause remained to justify it. The yaw-continuous normal change was not needed.
- rt19 bend, measured (`rt19BendLateralOffsetWithinCap`, seeds 1-6, five minutes each): per-step lateral offset on the yaw-continuous normal (mean of old and new yaw), divided by the 1.0-peak cap. On rt19 the maximum is 0.9999 x the cap (seeds 3-6; 0.19 and 0.25 on seeds 1-2), so rt19 never needs the allowance. On all r1s1 traffic the maximum is 1.169 x the cap (seed 4), under the 1.2 allowance. The earlier 249 m figure was not a measurement and is superseded by these numbers.
- Seed 777: fixed by D-P27 (deadLaneSpawnFraction 0.75); strict test passes. Resolved.
- Replay and traffic fixtures: whole GameCore suite (excluding the three long suites run separately) passes unchanged; no fixture shifted.
- RNG invariant test: `Harness.spawnDraws()` runs only the spawn call and counts draws by replaying a copy of the generator to the final state. Accepted and rejected attempts must cost the same count.
- Sweep: 0.25 and 0.75 now use 5 seeds; 0.5 (asserted) keeps all 13.
- Stall rule: a standing car is excused while a vehicle is within 20 m ahead in its lane or a red/redAmber signal controls its own lane with the stop line within 40 m ahead (a red signal elsewhere on the map no longer excuses it).
