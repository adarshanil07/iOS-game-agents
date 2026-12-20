# T-059 Gate times benchmarks without competing tests
owner: technical-architect · 2026-12-20 · decision: D-A20 · changed: `scripts/gate.sh`, `docs/ARCHITECTURE.md` §14

## What changed
The macOS step now builds once, lists the tests, then runs two sets:
- **Timed, one test at a time:** every GameCore bundle whose test sources read a clock (found by a scan; today RoadNetworkTests and TrafficAITests, 103 tests).
- **Rest, in parallel:** every other bundle (183 tests). Both runs use the same pattern, so together they cover all 286 listed tests.

The step fails if either run fails, reports a different number of tests than listed, or has zero tests. No test, limit or file in `Packages/` changed.

**Simulator run: no change needed.** The scheme sets `parallelizable = NO` on every bundle. In the log of the 23:41 gate, at most 1 test ran at a time there, against 116 on macOS.

## Proof
| Check | Result |
|---|---|
| New macOS step, 5 runs in a row with 15 CPU burners (15 cores, system load 22 to 189) | 5/5 pass; dual-road 0.143 to 0.211 ms, straight road 0.092 to 0.176 ms (limit 0.5) |
| Old step under the same burners | fails, dual-road 0.702 ms |
| Temporary 0.6 ms sleep in `TrafficDirector.step` at 40 vehicles, full gate | exit 1; both traffic benchmarks fail on macOS and on the simulator |
| Clock scan temporarily matching nothing, macOS step only | FAIL, "timed, serial () 0/0" |
| Time without burners, old and new alternated 3 times | old 15 to 17 s, new 26 to 27 s: 9 to 12 s slower. The old step failed 2 of those 3 runs |
| Full gate, iPhone Air | PASS, every bundle complete |

The burners were stopped (0 left) and both temporary edits reverted.

## Limits
- Under the burners the new step took 40 to 61 s (old: 25 s, one run), so on a very busy Mac the added time can pass 30 s.
- Benchmarks are still exposed to other programs on the Mac; only tests of the same run are kept apart.
- Running everything serially was rejected: 33 to 40 s slower.

## For qa-engineer
`CreditsUITests.testAboutDataLicencesListsOSMAttribution` failed once, in the run with the temporary sleep: after three taps on Pause, "Settings" was not found. It passed in the gates before and after. The cause was not investigated; it may be the sleep or an unreliable test.
