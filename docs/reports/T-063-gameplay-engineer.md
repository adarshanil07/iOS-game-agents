# T-063 Traffic keeps its line across road joints (gameplay-engineer)

Measured (autopilot over r1s1, both van seeds, traffic seeds 1406001, 1, 2, 3; largest sideways step of any non-player vehicle per tick):
- Before: 1017 m (a car on rt14 lane 0 took `successors().first`, which was a side road's start, because junction `j1416558856` sorts before `jn14`); the 3.65 m and 1.8 m steps at rt08/rt09 and rt14/rt15 were hidden behind it.
- After: 0.046 to 0.056 m per tick (bound 0.059 = 1.3 x the smoothstep peak of a normal lane change).

Changes
- Route links by geometry (pipeline `JointLinks`, same rule applied to r1s1.route.json by script; JSON compared with links and the new junctions removed: identical). Changed joints: jn05, jn06 (widening, lane k to k+1), jn08 (outer lanes end on the nearest lane), jn14, jn19. Added 19 junctions `jo_<road>` for the opposing carriageway chain, which had no links at all (cars on it vanished at each road end); these hold links only.
- TrafficAI: a car carries on in the nearest successor within 30 degrees of heading (never list order, never a side road); the sideways gap is kept and eased out over `laneChange.durationSeconds * gap / laneWidth` (same speed as a lane change). A mid-change car keeps its blend. A lane that ends (another lane has the same successor and lines up better) is entered no more near its end, its cars look for room from 3 x (indicator + change) of travel before the end, and hold a gap short of the end until there is room. A car with no road to carry on to drives straight on past the end until it is out of view.
- No new random draws; no dictionary iteration.

Pinned digests: no pinned traffic digest test changed (gate 100% green). Behaviour of r1s1 traffic does change (data and director), so a recorded replay of old r1s1 traffic would differ.

Not verified / known
- Autopilot with traffic seeds other than 1406001: seed 1 gets 3 crash penalties (before: 1), seeds 2 and 3 get 0 (before: 1 and 0). Cause: cars held at the end of an ending lane (rt14 lane 1) form a queue; the player in that lane meets slow cars just past the joint. Pinned seed 1406001: 0 penalties for both vans.
- Traffic does not see the player or cars across a road joint (pre-existing).
- No device or simulator play check; GameWorld untouched.
