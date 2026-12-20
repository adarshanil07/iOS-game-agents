# T-058a Lane-drop taper: driving and route data (gameplay-engineer)

Commits on task/T-058a-taper-driving: 5dc0992 (route file + world.json key, safe to merge for T-058b), then RoadNetwork/Driving/tests, then map pipeline.

- Route file: only rt09 (3.65/3.65/80) and rt15 (1.825/1.825/80) gained `startTaper`. No OSM cache exists in the repo (build/map-cache absent), so r1s1 was NOT rebuilt: the two tapers were added with a script (parse, add, write with sorted keys and compact separators; a no-op round trip is byte-identical). The pipeline now writes the same values (test: 5 to 3 lanes gives 3.65/3.65/80, edges meet the wide road at +-9.125).
- RoadNetwork: Segment.taper, locate uses the taper edges, taperNormal (surface distance, taper wins ties within 0.05 m, ignores surfaces more than 3 m above or below).
- Driving: RoadEdges.taperNormal (only if velocity points into it) used first by outwardNormal; PlayerDriver retries the slide once 0.05 m along -n, only for taper contacts. No pinned digest changed.
- Pipeline: BuildTuning.laneDropTaperMetres (required key), applyStartTapers, start/finish/stop-line/camera/van trigger lines and speed sign use the edges at their distance, build fails if a solid prop, building corner or opposing road lies on a taper.
- Tests: DrivingLaneDropTests (held lanes at 22/30 m/s, merge in taper, locate and monotonic route distance, taperNormal, rt20 lanes, route file tapers); lane scan now covers the full length of every road, only rt20's last half car length (nose) is exempt.

## Findings
- Holding a lane straight through a drop only scrapes, but each tick of sliding along the angled kerb costs about 1 minus the squared forward lean of the normal (the car does not turn), so the car slows from 30 m/s to a crawl (about 2.7 m/s after 8 s with full throttle) and keeps moving. A steering player merges cleanly (no contact).
- rt20 held lanes: every lane finishes (lanes 1 and 2 scrape the kerb on the last bend and arrive slowly). The run ends in the same tick the nose reaches the end of the road: finish is judged on distance + half length >= total, after the barrier check, so the nose is at most one tick of travel (0.5 m at 30 m/s) past the end, which equals RoadEdges.toleranceMetres. Above 30 m/s the end could be hit as a wall; not a fault at the tested speeds. Test asserts overshoot < tolerance.
- Mismatch not fixed (out of paths): lane links at the drops (architect note 3).
