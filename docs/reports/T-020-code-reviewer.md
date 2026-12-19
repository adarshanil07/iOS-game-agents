# T-020 code review
Owner: code-reviewer (saved by producer; reviewer has no Write tool) · Verdict: approve, 0 must, 4 should

Checked OK: ownership; no banned chain example left (A&Z used); banned list loaded first and build throws if missing; TagFilter drops brand/operator/name:*; shop slots use only spinOffId + category; determinism (sorted ids, sortedKeys, 1 cm rounding, -0 removed, byte-identical test); Swift 6 clean; no TfL call, key never read.

## Should (moved to T-020c)
1. Commands.swift ~172: `build` never audits its own output; road `name` flows into RoadData.ref (`ref ?? name`) unchecked. Run NameAudit on the output and delete + throw on any hit.
2. OverpassFetcher: caches any 200 JSON, incl. `{"elements":[],"remark":"runtime error…"}`. Require non-empty elements and osm3s.timestamp_osm_base, else try next endpoint.
3. BuildTests `failsClosedWithoutBannedList` uses a nonexistent repo root, so it passes for the wrong reason. Use a valid temp repo and assert the error is about the banned list.
4. Route `name` "Charlie Brown's to Crooked Billet" comes from level data; security-compliance to confirm (T-033 renames the section).

## Follow-ups
- LevelInput.swift `Defaults` holds modelling numbers in code; consider data/tuning.
- Dijkstra by linear scan ×40: fine for r1s1, slow for long sections.
- audit over data/routes/* not covered by a test; producer runs it with the real banned list.

## Re-review after T-020c (saved by producer) · changes-needed, 2 must, 3 should
Verified OK: own-way camera matching (cam1 op1532189723, cam2 op130751868, both opposing); vans as .mobileVan origin design on rt05/rt12/rt14/rt20, left side, 1.5 m verge from tuning; self-audit deletes and throws, prints entry numbers only; fetch rejects remark/empty/undated; failsClosedWithoutBannedList asserts bannedListUnreadable; determinism.
1. [must] Finish snaps to a graph node (RoutePlanner.swift ~1190-1215, RouteBuilder.swift ~1010): route ends ≈48 m short (5240.5 vs ≈5273 m; finish ≈152 m past cam2, not 200 m). Target the first node downstream of the finish projection (or add the projected point as last vertex); throw if the finish projection clamps to the polyline end and is >≈5 m away. Rebuild r1s1, expect ≈5273 m (±16).
2. [must] Fixture finish sits on a node so tests can't catch this: add a mid-segment finish fixture asserting length; tighten r1s1 test from >3000 to 5273 ±20 m.
3. [should] r1s1 test for van placement on a multi-road route (preceding road lengths + triggerDistance ≈ atM + start offset).
4. [should] HardeningTests ~1870/1873 assert the specific error message; throw on unknown van `side`.
5. [should] Commands.swift ~179-189: write to temp, audit, then move into place (don't overwrite the committed file before audit).
Follow-ups: finishSnapMetres reports projection distance; check the ≈16 m level-data inconsistency (way start ≈4750 vs section 4734); van placement field in contract (architect, T-020b).

## Verify fix round 2 (saved by producer) · approve, 0 must, 2 should
Musts 1-2 and shoulds 3-5 resolved; +16.8 m is level haversine vs WGS84 (+0.31-0.35% east-west), not a pipeline bug.
1. [should] RoutePlanner.swift:66 costs the last edge at full length; a finish <1/3 into a segment picks the previous edge and the build throws "ends N m short" (loud, not silent). Cost by projected partial length; fixture at ≈1820 m.
2. [should] RouteBuilder.swift:86 throws for a finish <1 m into the last road; drop that road instead.
Follow-ups: lateral limit (≈20 m) on finish projection; r1s1 length test headroom (compare to 5273×1.0035); tests for finish on a node / on the first road / start and finish on the same road.
