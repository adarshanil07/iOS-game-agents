# T-020 code review
Owner: code-reviewer (saved by producer; reviewer has no Write tool) · Verdict: approve, 0 must, 4 should

Checked OK: ownership; no "M&S" left (A&Z used); banned list loaded first and build throws if missing; TagFilter drops brand/operator/name:*; shop slots use only spinOffId + category; determinism (sorted ids, sortedKeys, 1 cm rounding, -0 removed, byte-identical test); Swift 6 clean; no TfL call, key never read.

## Should (moved to T-020c)
1. Commands.swift ~172: `build` never audits its own output; road `name` flows into RoadData.ref (`ref ?? name`) unchecked. Run NameAudit on the output and delete + throw on any hit.
2. OverpassFetcher: caches any 200 JSON, incl. `{"elements":[],"remark":"runtime error…"}`. Require non-empty elements and osm3s.timestamp_osm_base, else try next endpoint.
3. BuildTests `failsClosedWithoutBannedList` uses a nonexistent repo root, so it passes for the wrong reason. Use a valid temp repo and assert the error is about the banned list.
4. Route `name` "Charlie Brown's to Crooked Billet" comes from level data; security-compliance to confirm (T-033 renames the section).

## Follow-ups
- LevelInput.swift `Defaults` holds modelling numbers in code; consider data/tuning.
- Dijkstra by linear scan ×40: fine for r1s1, slow for long sections.
- audit over data/routes/* not covered by a test; producer runs it with the real banned list.
