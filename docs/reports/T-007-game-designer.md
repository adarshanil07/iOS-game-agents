# T-007 GDD revision with the user's decisions: game-designer report
owner: game-designer · 2026-12-19 · **INTERNAL ONLY: contains real shop names. Never copy this file, or any name in section 3, into `data/`, the app bundle, store listings or marketing (docs/SECURITY.md rules 10-11b).**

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

## 3. Internal real-name list (for security-compliance checklist item 1)
Source: OpenStreetMap via Nominatim, 2026-12-19. Addresses are as tagged in OSM.

### Chains (one spin-off per chain on every route)
| spinOffId | Real chain | Slots | OSM object (address) |
|---|---|---|---|
| so_c01 | Sainsbury's | r1s1_shop03; r1s1_shop13; r1s1_shop14; r3s1_shop02; r3s1_shop03 | way 25335396 (176 George Lane); way 23061412 (11 Walthamstow Avenue); node 14306853083 (petrol, Walthamstow Avenue); way 26503503 (1 Claps Gate Lane); node 14294193443 (petrol, Claps Gate Lane) |
| so_c02 | Tesco | r1s1_shop01; r1s2_shop09; r2s2_shop01 | way 27712730 (Southend Road, Woodford Green); way 6197541 "Tesco Lea Valley Extra" (1 Glover Drive) + node 14306853036 (petrol); way 28808114 (8 Gainsborough Road) |
| so_c03 | M&S Simply Food | r1s1_shop04 | way 88344408 (174 George Lane) |
| so_c04 | Shell | r1s1_shop02; r2s3_shop01 | node 10811915204 (Southend Road); way 951306805 (445 Wick Lane) |
| so_c05 | BP | r1s2_shop01; r3s1_shop01 | node 249237031 (Folly Lane); way 1189588927 (Newham Way) |
| so_c06 | Texaco | r1s2_shop03 | node 249237178 (339 Hall Lane) |
| so_c07 | KFC | r1s1_shop08; r1s2_shop10 | node 1964534425 (138 George Lane); node 4418035194 (158 Fore Street) |
| so_c08 | Subway | r1s2_shop02 | node 13183975922 (Folly Lane, in the forecourt) |
| so_c09 | Slug and Lettuce | r1s1_shop05 | node 1975218592 (184 George Lane) |
| so_c10 | Aldi | r1s2_shop06; r2s2_shop02; r3s1_shop05 | way 458658890 (Cork Tree Retail Park); way 1423250001 (Kirkdale Road); way 316688345 (5 Claps Gate Lane) |
| so_c11 | Lidl | r1s2_shop12; r3s1_shop04 | way 222834046 (6-16 Sterling Way); way 878928697 (4 Claps Gate Lane) |
| so_c12 | Asda | r2s2_shop04 | way 10804706 (1 Leyton Mills) + node 3307144851 (petrol) |
| so_c13 | JET | r2s1_shop01 | way 1068993046 (13-18 Hollybush Hill) |
| so_c14 | Waitrose | r1s1_shop12 | way 15137156 (92-96 High Road) |
| so_c15 | Morrisons | r1s1_shop15 | way 23061438 (Salisbury Hall Gardens) + node 14306853041 (petrol) |
| so_c17 | Istikbal (Turkish furniture chain) | r1s2_shop11 | node 2453710047 (125 Fore Street) |
(so_c16 unused: a Fore Street pub was dropped as beyond 200 m.)

### Retail parks (park sign only; branded units become their own slots after the survey)
| spinOffId | Real name | Slot | OSM |
|---|---|---|---|
| so_rp1 | Cork Tree Retail Park | r1s2_shop05 | way 676236386 |
| so_rp2 | Ravenside Retail Park | r1s2_shop07 | way 179180224 |
| so_rp3 | Leyton Mills Retail Park | r2s2_shop03 | way 25786760 |
| so_rp4 | Beckton Triangle Retail Park | r3s1_shop06 | way 316688346 |
| so_rp5 | Gateway Retail Park | r3s1_shop07 | way 316688349 |

### Former store
| so_bigbox_r1 | IKEA Tottenham, 6 Glover Drive (closed 2022 per press reports; not in OSM as a shop now) | r1s2_shop08 | building to be identified by the map-data task |
|---|---|---|---|

### Independents (each gets a made-up name; no person's names, checklist item 4)
| spinOffId | Real name | Slot | OSM (address) |
|---|---|---|---|
| so_i_r1_01 | International Supermarket | r1s1_shop07 | node 1012420461 (146-150 George Lane) |
| so_i_r1_02 | The Wood Oven | r1s1_shop09 | node 1012420457 (126 George Lane) |
| so_i_r1_03 | Lizard Lounge | r1s1_shop06 | node 1975218563 (186-188 George Lane) |
| so_i_r1_04 | Mother Hubbard's Fish & Chips | r1s1_shop11 | node 1985559267 (65-67 High Road) |
| so_i_r1_05 | The George (pub) | r1s1_shop10 | way 1060529595 (70-74 High Road). May belong to a pub group; security-compliance to check |
| so_i_r1_06 | Freddy's Rooster (person's name) | r1s2_shop13 | way 1013369113 (30 Sterling Way) |
| so_i_r1_07 | Big Eat German Doner | r1s2_shop14 | node 9349272562 (Sterling Way) |
| so_i_r1_08 | Chicken Village | r1s2_shop04 | node 5348963570 (289 Hall Lane) |

### Considered and left out (too far from the route, under 200 m test)
Pure Fuels (Harbet Road), Gulf and Oakhill service stations (Hale End), Esso (Chigwell Road), the Chingford Road takeaways and pub south of Crooked Billet, Fore Street shops beyond 200 m, Gallions Reach Shopping Park and its Tesco Extra (about 1 km south of the A13), Asda Beckton.

## 4. Notes for QA and security-compliance
- Bundle name search (rule 11b): use exact, case-sensitive full names. Generic names collide with road names: "The George" matches "the George Lane Roundabout"; "JET" and "Shell" are common words. Whitelist road and place names (George Lane, Charlie Brown's, Green Man, Crooked Billet).
- Place names that echo businesses or characters stay as road names in-game (Charlie Brown's Roundabout, Green Man, Crooked Billet). Marketing copy avoids "Charlie Brown" (D-28).
- Colour families are written as families only; art-audio must shift hue, shade or proportions (rule 11).

## Sources
- OpenStreetMap Nominatim search results, 2026-12-19 (ODbL).
- IKEA Tottenham closure: https://www.itv.com/news/london/2022-03-30/ikea-to-close-major-london-store-affecting-450-jobs , https://enfielddispatch.co.uk/ikea-announces-closing-date-as-site-goes-up-for-sale/
