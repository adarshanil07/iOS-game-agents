# T-120 Traffic follow-ups (gameplay-engineer), written without building (disk); the queued gate verifies

- deadLaneFraction: now `TrafficTuning.flowM2.deadLaneSpawnFraction` (validated 0...1); hard-coded 0.5 removed. `TrafficFairMergeSweepTests` records max hold at 0.25 / 0.5 / 0.75 (printed; only 0.5 asserted <= 4.5 s). Numbers: read from the gate log ("T-120 deadLaneSpawnFraction").
- Escape (relocated) spawn pose now goes through `isVisible` again before the car is added.
- Stale comment on deadLaneFraction removed; `playerBeside` doc fixed and its margin named (`playerBesideMarginMetres`); sideways factors named (`laneChangePeakFactor`, `bendAllowanceFactor`).
- Sideways allowance: kept at 1.5, NOT 1.2. Not measured (no build possible). Hypothesis: at the rt19 249 m corner the new pose carries the next piece's yaw, so the averaged-yaw sideways projection in `limitedSideways` counts along-road travel as sideways. Follow-up: measure along the yaw-continuous lane normal and then try 1.2.
- Seed 777 (D-P24): not investigated by running; withKnownIssue kept with the measured 1.6 m/s (bound 1.5).
- Replay fixtures vs vehicle-ID order: ids are still allocated at append, spawn order unchanged; the escape-visibility check can drop a spawn that was kept before, so fixtures that include traffic may shift. Gate will show.
- New tests: TrafficFollowUp120Tests (RNG state after rejected vs accepted spawn, reverse-direction joint block, tuning-driven dead-lane share), TrafficR1S1OverlapTests (seeds 1-6, 5 min, SAT overlap + 10 s stall), TrafficFairMergeSweepTests.
- Not done: "merge test passes without the maxSidewaysStep change" (needs the 1.2 experiment).
