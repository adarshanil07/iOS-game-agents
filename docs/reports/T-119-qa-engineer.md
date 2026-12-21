# T-119 QA: ending-lane hold re-measure (after T-118)

Measured 48 traffic seeds (1406001-3, 777, 4242, 90210, 31337, 555, and 9137..14480 step 137), van 11, start lane 0.
- Hard contacts: none on any seed.
- Hold: 46 seeds <= 3.8 s (31337, 90210, 555: 0.0, 0.0, 1.07 s). Over 4 s: seed 11329 = 4.2 s, seed 13795 = 4.4 s.
- Worst before T-118 was 5.6 s (90210), so BUG-T098b-2 is resolved for all named seeds; T-119 resolved by T-118 for those.
- BUG-T119-1 (low): seeds 11329 (4.2 s) and 13795 (4.4 s) still exceed the 4 s bound. Designer ruling needed: raise the bound to 4.5 s or fix TrafficAI.
- Tests: `carefulDriverInTheEndingLaneMerges` strict on 11 seeds (8 named + 9822, 12288, 12973); `endingLaneHoldKnownSlowSeeds` keeps withKnownIssue on the two failing seeds only.
- Both stepTimeWith... tests pass unloaded (0.61 s, 0.69 s).
