# T-127 traffic step-time tests (qa-engineer)

Change: both benchmarks (TrafficDeterminismTests, TrafficFollowUpTests) now time 200 batches of 8 steps after the existing warm-up (1800 / 1200 steps) and assert the quietest batch average is under 0.5 ms. The bound is unchanged. Short batches fit in one scheduler slice, so a quiet one reflects the code, not the load.

Before (5 batches of 240 steps, machine at load ~27): 0.59 ms and 0.80 ms, both failed.

Scratch proof (not committed):
- 2x slowdown (step called twice per timed step): 0.67 ms and 0.78 ms, both FAIL as required.
- Under load (load average 27 to 72 plus a parallel swift build): 3 of 3 runs pass; quietest 0.29 to 0.32 ms and 0.39 to 0.42 ms (medians 0.5 to 0.9 ms, which the old method would have failed).
- Caveat: an unloaded debug run measures about 0.23 ms and 0.29 ms, so a 2x slowdown is 0.46 ms on the first test and would still pass on a fully quiet machine. The bound was not changed as instructed; the dual-road test catches 2x there.
