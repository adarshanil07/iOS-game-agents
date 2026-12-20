# T-057 Lane-drop taper: contract and T-058 guide
owner: technical-architect · 2026-12-19 · decision: D-A19 (the rules and why)

## Contract
| File (CoreContracts) | Change |
|---|---|
| `DrivableEdges.swift` (new) | `StartTaper` (always valid: finite, not negative, slope at most 0.1), `DrivableEdges(width:taper:atDistance:)` with `outwardNormal(onRight:forward:)`, `RoadData.drivableEdges(atDistance:)`, `laneWidthMetres`, `startTaperFits` |
| `RouteData.swift` | `RoadData.startTaper: StartTaper?`, nil by default and left out of the JSON when nil. Decoding refuses a taper longer than the drivable road |
| `Subsystems.swift` | `RoadQuerying.taperNormal(near:maxDistance:)`, default nil, so fakes need no change |

## Data for r1s1
The roads share a centreline point at each joint, so half the lost width goes on each side (edges meet exactly).

| Road | left | right | length | kerb angle | speed into kerb at 30 m/s |
|---|---|---|---|---|---|
| rt09 (route 1750 m) | 3.65 | 3.65 | 80 | 2.6 degrees | 1.4 m/s |
| rt15 (route 3807 m) | 1.825 | 1.825 | 80 | 1.3 degrees | 0.7 m/s |

A scrape is anything up to 8 m/s. I checked the first 120 m of both roads in the current route file: no props or buildings within reach, and no signals or cameras on either road. The slip roads at both joints leave on the left through the taper; that is fine (union).

## T-058 call sites
**1. Pipeline** (`tools/MapPipeline/Sources/MapPipelineCore/Build`)
- `RouteBuilder.swift`, after the route roads are built and before vans, cameras, lines and signs: for each consecutive route pair where the next road is narrower and the end points match, set `startTaper` with half the difference per side. Length = min(tuned length, road length). Fail the build if `StartTaper` returns nil or `startTaperFits` is false.
- Tuned length: `world.json: laneDropTaperMetres` = 80, read beside `defaultLaneWidthMetres` in `LevelInput.swift:92`. The game-designer owns that file.
- After props and buildings exist, fail the build if a solid prop, a building or an opposing road lies in the extra surface.
- Replace `halfWidth` with the edges at that distance in: `Features.swift` 18 (stop line), 100 and 126 (camera trigger lines), 121 (van on the verge); `RouteBuilder.swift` 159-160 (start and finish), 229 (speed sign). Otherwise a car in the taper could pass outside a trigger line. `crossLine` needs a left and a right value.
- Rebuild r1s1. Only rt09 and rt15 should change. Known T-020d items may also show up in a rebuild; if so, report them.

**2. RoadNetwork**
- `RoadGraph+Storage.swift` `Segment`: add `taper: StartTaper?` (nil once `cum >= lengthMetres`, which keeps the hot loop cheap).
- `RoadGraphBuilder.swift` 86: fill it. 138-141 (`driveBoxes`): pad by the larger edge at `cum`, or the grid misses taper points.
- `RoadGraph+Locate.swift` `nearest`: when `seg.taper` is set, compute `out` from `DrivableEdges(width:taper:atDistance: seg.cum + u)`. Leave the cost alone: nearest lane centre still wins, which is the lane rule in D-A19.
- `taperNormal(near:maxDistance:)`: find the nearest drivable surface by `out` and `e`, NOT by lane centre. If it has a taper at that distance (ties within 0.05 m go to the taper) return `outwardNormal(onRight: s > 0, forward: (dx, dz))`, else nil.

**3. Driving** (`GameCore/Driving`)
- `RoadEdges.outwardNormal`: first try `road.taperNormal(near: point, maxDistance: 1)`; use it only if the car's velocity has a positive component along it. Otherwise keep today's code. Why it matters: just past the joint, `locate` with a long reach can pick the END of the wide road, and today's code then returns a head-on normal (a wreck).
- `PlayerDriver.resolveBarrier`: the slide runs parallel to the kerb, so it should stay clear. At a bend in the centreline it may not, and the car would then be held in place. If the slid position is off the road, retry once moved 0.05 m along `-n` before falling back to the old position. Only do this when the taper normal was used, so other contacts are unchanged.

**4. Rendering** (`GameWorld/Geometry/RouteGeometry.swift`)
- `RoadRibbon`: insert a point at `startTaper.lengthMetres`, so edges are straight between points. Evaluate edges at `ribbon.arc[i]` and `arc[i + 1]`.
- `joinedRibbons` `width` test: compare a's lane width with b's START edge width. Without this the 4.5 degree turn at rt08/rt09 is not mitred and leaves a wedge of about 0.7 m at the outer edge.
- `addRoad` asphalt quads, deck sides and parapets, and `addKerbs`: use per-end offsets, not one `left`/`right`.
- `addLaneLines`: lines between lanes stay put. The solid line on the right edge follows `edges.right`.
- `JunctionClipper`: `halfWidth` (init line 60, box padding, `onSegment`) needs left and right edges at the distance along the surface. Otherwise the slip road's kerb is drawn across the taper.

## Tests T-058 needs
- r1s1: each lane of rt08 and rt14 held straight on at 22 and 30 m/s: only scrapes, never a crash or wreck, and the car keeps moving.
- The same with a merge inside the taper: no contact.
- `locate` in the taper gives the outermost lane of rt09/rt15, and route distance never goes backwards across the joint.
- Rendered kerb points against `drivableEdges`, within 0.1 m.

## For the producer
1. T-058 also needs `data/tuning/world.json` (one key) from the game-designer, or permission for the engineer to add it.
2. The T-058 line "lane scan covers the full length of every road" cannot hold at the end of rt20: it is the last road, so the car's nose leaves the map there. Exempt the last road only.
3. Found, not part of this: lane links do not match the geometry at the drops. rt08 lanes 0, 1, 2 link to rt09 lanes 0, 1, 2, which sit 3.65 m to the right; the lanes that line up are rt08 1, 2, 3. Traffic may visibly shift sideways there. I did not check how TrafficAI draws it; worth a look in the T-058 screenshots.
