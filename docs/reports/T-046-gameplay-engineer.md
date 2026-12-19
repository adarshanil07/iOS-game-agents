# T-046 report (gameplay-engineer)

1. cameraPassed: emitted in `CameraEnforcer` exactly as the T-044 report says (`Pass.reportedPassed`; fixed camera after `resolve`; van from `lastRemaining` read before the far check). Tests: `CameraPassedTests`. Not done here: the `FeelPlanner.cues(for: [.cameraPassed])` is empty test lives in GameServices (outside this task's paths).
2. Traffic seeds: `ModeRules.seeds.trafficSeedBySection` and `ModeRules.trafficSeed(forSection:) -> UInt64?`. `CoreTuning.validatePayoutAndScoring` fails the load for a Time Trial section with no seed or a negative one; a non-integer value fails the JSON decode. Tests: `TrafficSeedTuningTests` (fixtures built in memory; `modes.json` not edited here; merged task/T-047-seeds).
3. T-024c: amber brake cap (`SignalStop.brakeMps2`), far-signal skip plus cached signal index, opposing full scans staggered by slot, lane-width sums cached, despawn fix at `TrafficDirector+Spawning` (no `!frames.isEmpty`), DualRoad benchmark (about 0.12 ms against the 0.5 ms bound, unchanged). The r1s1 anchor-jump test already exists (`DrivingR1S1OncomingTests`).
Pinned digests: none changed. DrivingR1S1Tests still completes the route.
