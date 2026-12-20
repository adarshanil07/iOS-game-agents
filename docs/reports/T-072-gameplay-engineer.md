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

Not verified: simulator/app run (GameCore only); human play (autopilot only); other sections than r1s1; the drop at 1750 m and widening joints are covered only by the existing tests, not re-measured. Proposal: none for data/tuning.
