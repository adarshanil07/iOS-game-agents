# T-047 Time Trial traffic seeds and van-pass wording
owner: game-designer · 2026-12-19 · decision: GDD D-43

## modes.json
Added `seeds.trafficSeedBySection`; the `seeds.timeTrial` note now points to it. `data/levels` is unchanged.

Compared by eye, using a search for `"trafficSeed": <number>` in `data/levels` (7 hits, 7 sections) and a read of the edited block:

| Section | data/levels | modes.json |
|---|---|---|
| r1s1 | 1406001 (r1_a406_westbound.json:63) | 1406001 |
| r1s2 | 1406002 (r1_a406_westbound.json:154) | 1406002 |
| r2s1 | 1212001 (r2_a12_westbound.json:24) | 1212001 |
| r2s2 | 1212002 (r2_a12_westbound.json:36) | 1212002 |
| r2s3 | 1212003 (r2_a12_westbound.json:53) | 1212003 |
| r3s1 | 1313001 (r3_a13_eastbound.json:14) | 1313001 |
| r4s1 | 1111001 (r4_m11_southbound.json:27) | 1111001 |

**JSON syntax:** checked by reading only (braces, commas, quotes in the edited block). No parser was run, because this role has no shell. To confirm: `python3 -m json.tool data/tuning/modes.json > /dev/null`.

## GDD
- 4.6.1: a van pass ends on the first tick on the van's carriageway at or past the van (d >= `atM`) after a tick before it. Leaving the carriageway no longer ends it. One end per pass; a new pass needs the van more than 300 m ahead again. Source: T-044 report, D-A17 and the `cameraPassed` doc comment.
- 4.11: the Time Trial seed row names `modes.json: seeds.trafficSeedBySection`.
- Decision log: D-43.

## For the engineer (T-046)
- `seeds` now mixes strings and one object, so it cannot decode as `[String: String]`. A search of `Packages/**/*.swift` in this worktree found no code reading it yet.
- Suggested test: `trafficSeedBySection` equals the `trafficSeed` values in `data/levels`, same section ids both ways.
