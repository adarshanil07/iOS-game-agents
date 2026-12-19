# T-001 research notes (game-designer)
owner: game-designer · 2026-12-19

## Sources used
- OpenStreetMap via Overpass (`maps.mail.ru` mirror; overpass-api.de and two other mirrors timed out). ODbL: credit "© OpenStreetMap contributors".
- Wikipedia junction tables: https://en.wikipedia.org/wiki/M11_motorway, https://en.wikipedia.org/wiki/A12_road_(England)
- roads.org.uk M11 J5 page (https://www.roads.org.uk/motorway/m11/100): "Some turns restricted".
- 1996 statutory instrument for north-facing slips at J5 (https://www.legislation.gov.uk/uksi/1996/1538/made), later abandoned (Wikipedia).
- Genre check (Traffic Racer-style games): near misses reward close passes, combos multiply and reset after a few seconds without another near miss, a bonus for holding a high speed (about 100 km/h). Taken as expectations only, no values copied.
- No Google Maps or Street View used.

## M11 J5 (Loughton)
Overpass: motorway and motorway_link ways within 1.2 km of J5 node 134116.
- Northbound carriageway (way 129127529) reaches node 134116 (ref=5) and splits into link 4276417 (destination Loughton, A1168) and main carriageway 683102260 (destination Cambridge; Stansted). That is a **northbound exit south of the junction** (south-facing).
- Links 4276421/4276422 → 23678968 → 129635683 → 23678983 (destination London, M11) end on the southbound carriageway (way 2968752, running south). That is a **southbound entrance** (south-facing).
- No link from the A1168 towards Cambridge and none from the southbound carriageway towards Loughton.
- All ways near J5: maxspeed 70 mph, lanes 3.
- Wikipedia: J5 southbound "No access"; north-facing slips proposed in 1996 and abandoned in 1998.
- **Conclusion:** south-facing slips only. "Southbound from J5 to J4" is drivable as a start (the run starts on the southbound on-slip from the Chigwell Lane roundabout). Northbound from J5 is not possible. J5 to J4 is about 6.3 km (11.4 mi to 7.5 mi); at 70 mph that is about 3.4 min, at game speed (about 40 m/s) about 2.6 min, so one section.
- Camera node 12985690792 (51.6121, 0.0523) on the M11 is tagged maxspeed 50 mph, direction forward: probably a 50 mph stretch towards J4. Unverified.

## Route 1, A406 westbound
- Junction nodes in order (OSM names): Charlie Brown's (node 328430; roundabout ring ways tagged A113 around 51.594, 0.037), George Lane Roundabout (B168), Waterworks / Waterworks Corner (A104), Crooked Billet Interchange, Cooks Ferry, Angel Road Junction, Great Cambridge Road Roundabout (node 1447892067; the A10 crosses at about 51.613, −0.087).
- maxspeed on A406 ways by longitude band: 40/50 mph east of −0.034, 30/40/50 between −0.054 and −0.014, 30/40 west of −0.054. Lanes 2 to 3 (up to 5 at junctions).
- Speed cameras within 30 m of A406/A12/A13/M11 ways (25 nodes found). On r1: node 256248047 (51.59628, 0.02742, 50 mph, near George Lane) and node 1430128087 (51.60540, −0.02470, 50 mph, just west of Crooked Billet). Neither has a direction tag. None found on r1s2.
- Length estimate: about 4.4 km (r1s1, to 200 m past the second camera) + about 4.0 km (r1s2) = about 8.4 km. At the limits that is about 7 min in total, hence sections.

## Section vs scale (decision D-02)
- At real limits r1 takes about 7 min and r2 about 7 min. Scaling the map to about 40% would fit 3 min but breaks lane widths, junction shapes and building positions (realism rule), and puts real cameras and limit signs in the wrong places. 1:1 with sections keeps every real detail and lets the pipeline use OSM coordinates directly.
- Section length targets 2 to 4.5 km: about 2 to 3 min at game speeds (25 to 35 m/s average), about 3 to 3.5 min at the posted limits (Clean Licence).

## Route 2 and 3 camera candidates
Listed with OSM ids in `data/levels/r2_a12_westbound.json` and `data/levels/r3_a13_eastbound.json`, including nearby cameras deliberately excluded. Section boundaries on r2 use Wikipedia mileages and are unverified.

## Enforcement data gaps
OSM has few red-light, bus-lane and box-junction cameras in this area (some `type=enforcement` relations with `enforcement=access` / `traffic_signals` exist further south, none matched our routes). See GDD open question Q5 (TfL published locations, licence to be checked by security-compliance).

## Economy check (against MONETIZATION.md budget)
- Typical r1s1 Time Trial (about 126 s): distance 440 + near misses about 1,575 (15 × 75 × 1.4) + speed bonus 600 + clean stretches 500 + finish 500 = about 3,600 points → 360 Coins + 200 finish bonus = about 560 Coins (target 600). About 360 XP.
- Cars total 180,000 Coins (budget 180,000). Upgrades about 122,400 (budget 120,000). Cosmetics about 47,900 (budget 50,000).
- First new car (Longbox, 5,000, level 2): about 30 min at about 10,000 Coins/hour.
- Level 30 needs 139,200 XP: about 19 hours at about 7,200 XP/hour.

## For other agents
- technical-architect: `world.json: simulation.fixedTickHz` is a proposal; seeds in `modes.json: seeds`. Level files hold OSM ids and `verified` flags for the map pipeline.
- growth-liveops: mode name "Slip Away" (alternatives "Shake the Tail", "Out of Sight") and the car and police placeholder names ("Capital Patrol") need trade mark checks.
- security-compliance: car names in `cars.json`, police placeholder name, custom-plate bad-word list, TfL camera data licence (Q5).
- monetization-strategist: GDD keeps Coins/XP naming, adds stripes as a cosmetic group and sets cosmetics to "own once, use on every car".
