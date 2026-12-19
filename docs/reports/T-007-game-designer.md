# T-007 GDD revision with the user's decisions: game-designer report
owner: game-designer · 2026-12-19 · Real shop names were removed from this file by T-013 (docs/SECURITY.md R-19). **Real names: secrets/shop-names.md (local only).** Never copy a real name into a tracked file, `data/`, the app bundle, store listings or marketing (docs/SECURITY.md rules 10-11b).

## 1. What changed
- `docs/GDD.md`: title Slip Away (working title); mode renamed Shake the Tail everywhere; 13+ with the competitive switch (new 5.1); no ATT, no age gate, no tracking; fixed 7-day calendar, no random rewards; camera sourcing rewritten (4.6); stats (6.4); achievements (6.5); shop spin-offs (new 6.6); purchases and ad caps (7); live events (new 7b); scope rows; decision log D-07, D-12 revised, D-18 to D-29 added; section 11 now has no open user questions and a table of cross-document differences (X-1 to X-13).
- Mode id `policeEscape` renamed to `shakeTheTail` in modes, scoring, enforcement, progression, boost, challenges, tutorial (`firstShakeTheTailRun`). `modes.json` gains `modeNames` and `competitiveSwitch`; `medals.shakeTheTailScore`.
- `challenges.json`: new `stats` catalogue with exact counting rules, including `routesFinished` and `metresDrivenByCar`; `d_chain_5` renamed `d_chain_x2` (the text always said x2).
- `economy.json`: calendar rules made explicit; `adCaps` and `iapGrants` mirrored from docs/MONETIZATION.md; starter-pack car = Zing; event paints and plate frames; car-wheel cosmetics noted as rims (no reward wheel).
- `enforcement.json`: `cameraSources` block and the About-screen note.
- New `data/tuning/events.json` (13 weeks, relative to launch day, no real dates) and `data/tuning/achievements.json` (24, 680 points, from GROWTH 1.3).
- Level files: every camera has `source` and `illustrative`; design camera slots (red-light, bus-lane, box-junction) with anchors; `shops[]` slots per section; spin-off catalogue in `routes.json`.

## 2. Method and limits
- Overpass API was unreachable all session (502, timeouts, a mirror with a missing database). Shop positions come from the OSM Nominatim search (category searches in route bounding boxes), then filtered by distance from the route key points. Every slot is `verified: false`; slots marked `visibility: verify` may be outside the 200 m side-road reach and must be confirmed by the map-data task with an along-route buffer query.
- Traffic signals, bus lanes and yellow boxes could not be queried, so design camera anchors use junction key points and estimated coordinates; the rule is "drop if the anchor is not found", never invent.
- Small shops on minor side roads within 200 m may be missing; the map-data task should run a 200 m buffer query for `shop=*` and `amenity=fuel|pub|bar|cafe|fast_food|restaurant|car_rental` and add slots.

## 3. Shop slots (slot ids, types and positions only)
Real names, OSM object ids and the real-to-spin-off mapping: secrets/shop-names.md (local only, git-ignored). Positions are the slot coordinates in `data/levels/*.json`.

### Chain spin-offs (one spin-off per chain on every route)
| spinOffId | Shop type | Slots |
|---|---|---|
| so_c01 | supermarket (+ fuel) | r1s1_shop03; r1s1_shop13; r1s1_shop14; r3s1_shop02; r3s1_shop03 |
| so_c02 | supermarket (+ fuel) | r1s1_shop01; r1s2_shop09; r2s2_shop01 |
| so_c03 | convenience food store | r1s1_shop04 |
| so_c04 | fuel station | r1s1_shop02; r2s3_shop01 |
| so_c05 | fuel station | r1s2_shop01; r3s1_shop01 |
| so_c06 | fuel station | r1s2_shop03 |
| so_c07 | fried-chicken fast food | r1s1_shop08; r1s2_shop10 |
| so_c08 | sandwich fast food (forecourt) | r1s2_shop02 |
| so_c09 | bar | r1s1_shop05 |
| so_c10 | discount supermarket | r1s2_shop06; r2s2_shop02; r3s1_shop05 |
| so_c11 | discount supermarket | r1s2_shop12; r3s1_shop04 |
| so_c12 | supermarket (+ fuel) | r2s2_shop04 |
| so_c13 | fuel station | r2s1_shop01 |
| so_c14 | supermarket | r1s1_shop12 |
| so_c15 | supermarket (+ fuel) | r1s1_shop15 |
| so_c17 | furniture store | r1s2_shop11 |

(so_c16 unused: a pub slot was dropped as beyond 200 m.)

### Retail parks (park sign only; branded units become their own slots after the survey)
| spinOffId | Shop type | Slot |
|---|---|---|
| so_rp1 | retail park | r1s2_shop05 |
| so_rp2 | retail park | r1s2_shop07 |
| so_rp3 | retail park | r2s2_shop03 |
| so_rp4 | retail park | r3s1_shop06 |
| so_rp5 | retail park | r3s1_shop07 |

### Former store
| spinOffId | Shop type | Slot | Note |
|---|---|---|---|
| so_bigbox_r1 | closed big-box furniture store | r1s2_shop08 | building to be identified by the map-data task |

### Independents (each gets a made-up name; no person's names, checklist item 4)
| spinOffId | Shop type | Slot |
|---|---|---|
| so_i_r1_01 | supermarket (independent) | r1s1_shop07 |
| so_i_r1_02 | Turkish-style takeaway (T-033/T-035; matches routes.json) | r1s1_shop09 |
| so_i_r1_03 | bar | r1s1_shop06 |
| so_i_r1_04 | fish and chips | r1s1_shop11 |
| so_i_r1_05 | pub (may belong to a pub group; security-compliance to check) | r1s1_shop10 |
| so_i_r1_06 | fried-chicken takeaway (real name has a person's name) | r1s2_shop13 |
| so_i_r1_07 | doner takeaway | r1s2_shop14 |
| so_i_r1_08 | fried-chicken takeaway | r1s2_shop04 |

### Considered and left out
Several fuel stations, takeaways, a pub and a shopping park were beyond the 200 m test; list in secrets/shop-names.md.

## 4. Notes for QA and security-compliance
- Bundle name search (rule 11b): use exact, case-sensitive full names from secrets/banned-names.txt (one per line, local only). Some short names are common words or collide with road names; whitelist road and place names (George Lane, Charlie Brown's, Green Man, Crooked Billet).
- Place names that echo businesses or characters stay as road names in-game (Charlie Brown's Roundabout, Green Man, Crooked Billet). Marketing copy avoids "Charlie Brown" (D-28).
- Colour families are written as families only; art-audio must shift hue, shade or proportions (rule 11).

## Sources
- OpenStreetMap Nominatim search results, 2026-12-19 (ODbL).
- Press sources for the former store: secrets/shop-names.md.
