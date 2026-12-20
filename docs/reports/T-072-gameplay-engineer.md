# T-072 Traffic merges fairly where a lane ends (gameplay-engineer)

Root cause: traffic perceived by road id, so across the rt14 (3 lanes) to rt15 (2 lanes) joint it could not see the player or other cars. The player keeps straight on in the ending lane and ends up on the line between rt15 lanes 0 and 1; a car from lane 2 eased into rt15:1 beside it at 20 m/s.

Changes (Packages/GameCore/Sources/TrafficAI):
- `TrafficDirector+Perception.swift` (new): per-road joint table (next road, lane, offset), `shift` to put cars of the next/previous road on one distance scale, `projection` of a free-steering vehicle (player, police) onto the next road.
- Leader search continues 200 m into the next road; lane-change gap checks (`laneIsClear`) look across the joint both ways, for traffic and the player.
- A car whose lane carries on to a lane the player will straddle slows for the player, also when the player is alongside.
- A car held at the lane end for longer than one indicator plus one lane change (3.5 s, from traffic.json) may move over when the other car has room to stop (min gap plus closing speed squared over twice the hard brake), the same for traffic and the player. Traffic in the lane it asks for slows for it (zipper). An ending lane with no escape lane no longer holds for good.
- No new random draws, no dictionary order; tuning untouched.

Measured (careful autopilot, pinned seeds, 3600-3900 m window; "stall" = player under 2 m/s for over 4 s):

| | before | after |
|---|---|---|
| crashes, traffic 1406001, all 10 van seeds | 1 each | 0 |
| crashes, 8 traffic seeds | 1 (1406001) | 0 |
| runs with a stall over 4 s, 8 traffic seeds | 6 of 8 | 0 of 8 |
| seconds under 2 m/s in window, 8 seeds | 62 | 11 (longest 2 s) |
| finish time s (1406001 / 1406002 / 1406003 / 777 / 4242 / 90210 / 31337 / 555) | 291.8 / 258.4 / 268.5 / 273.8 / 269.0 / 276.5 / 280.8 / 264.0 | 263.5 / 268.8 / 259.7 / 264.4 / 268.9 / 266.0 / 261.1 / 266.9 |

Van seeds do not change the traffic run (identical results for all 10).

Tests: `TrafficFairMergeTests` (3 van seeds no contact; 7 other traffic seeds no contact and no stall over 4 s). Full `swift test` for GameCore passes, including the 1750 m lane drop and joint tests and the traffic step-time bound.

## Review fixes

- Player reaction room: `laneIsClear` now asks, for the player coming up behind (forced or normal change), for min gap + closing x `playerReactionSeconds` + closing^2 / (2 x comfortableBrake). New key `following.playerReactionSeconds` = 1.0 in traffic.json (note, Decodable field, validation >= 0); no existing key fit (timeHeadwaySeconds is a following headway, not a reaction). Test `TrafficPlayerReactionTests`: written first and failing (a standing held car let a 50 mph player 1 s late hit it), now passes for gaps 5-300 m, car accel 0 and 2 m/s^2, and for normal changes at car speeds 8-20 m/s. The normal change was already covered in part by the 2 s closest-approach rule; the new rule adds the reaction margin there too.
- `shift` has no array literal; it also follows a second joint (both ways); the leader search does the same where roads are shorter than the 200 m look-ahead. A third joint is not followed (limit).
- New tests (`TrafficPerceptionTests`): stationary and creeping (1.5 m/s) player at a joint, reversing player, side road and wrong-lane car ignored, `shift` one and two hops, leader across two joints, `laneIsClear(braking:)` gaps.
- Re-measured (careful autopilot, 3600-3900 m window): 0 contacts on all 8 traffic seeds; no stall over 4 s; seconds under 2 m/s 14.1 in total (was 11; longest 2.6 s, was 2); finish times 263.5 / 266.5 / 263.0 / 264.4 / 268.9 / 266.0 / 261.1 / 266.9 (1406001 / 1406002 / 1406003 / 777 / 4242 / 90210 / 31337 / 555). Held cars still get going: the extra room costs about 3 s of total slow time over 8 runs.
- 1750 m lane drop and widening joints: existing `TrafficJointTests` (no sideways step above one normal lane change, nothing vanishes in view, drop tests) pass. Step time, 40 vehicles: 0.107 ms single road, 0.141 ms dual road (bound 0.5 ms).
- Full `swift test` for GameCore (--no-parallel) passes.

Not verified: simulator/app run (GameCore only); human play (autopilot only); other sections than r1s1; the player's real braking rate (the rule assumes the comfortable rate, the test brakes at the hard rate 1 s late); a third joint ahead or behind.

## Round 3

- The player obstacle loop in `leader` now looks two joints ahead like `shift`: a player on the middle road whose lane runs on into the car's lane of the third road counts as a leader. Test `playerProjectingTwoJointsAhead` failed first, passes now. `playerTwoJointsAhead` (car 22 m/s, standing player 4 m into the third road, 34.9 m middle road) already passed: the scratch scan sees a player in its own lane two joints ahead; only the projecting case was missing. Same 200 m look-ahead limit; no allocation added.
- `TrafficPlayerReactionTests`: the simulated player now brakes at comfortableBrakeMps2 after 1 s and the smallest gap must stay >= minGapMetres - 0.1. It passed without any rule change (gaps 5-300 m, car accel 0 and 2, car speeds 8-20), so the rule is sound for the comfortable rate.
- Measured again (careful autopilot, 3600-3900 m window): 0 contacts on all 8 traffic seeds, no stall over 4 s (longest 2.6 s), 13.2 s total under 2 m/s (was 14.1). Finish times 263.5 / 266.5 / 263.0 / 264.4 / 268.9 / 266.0 / 261.1 / 266.9 (1406001 / 1406002 / 1406003 / 777 / 4242 / 90210 / 31337 / 555), unchanged.
- Step time, 40 vehicles: 0.157 ms (quietest of 5 batches, bound 0.5 ms; timing is noisy on a loaded Mac, earlier 0.107-0.141).
