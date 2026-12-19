# T-004 research notes (growth-liveops, 2026-12-19)

## What was searched (WebSearch, standard mode)
- "Ringroad Rush" / "Ring Road Rush": no exact App Store title. Near: Road Rush Puzzle, Ring Race (Falkrus Tech), Wrong Way Rush!, Road Rush Racer (Microsoft Store).
- "Capital Weave": no exact title. Near: Capital Fun! (PLVS Games), Weave (Kirwana), Weave Craft, WeaveQuest.
- "Flyover Dash": no exact title. Near: Fly Over 3D, Dive Dash, Flap 'n' Dash.
- "Rush Hour Getaway": none; but Rush Hour is a franchise (Rush Hour 3D: Car Game 12+/13+, ThinkFun puzzle). Rejected.
- "Close Call London": none; near "Escape: Close Call" (Tarboosh Games, car chase with near-miss scoring, iOS announced). Rejected.
- "Roundabout Run": exists (driving game, 4+, Olena Kalynychenko) and "Roundabouts!" (Full Fat Productions, 12+). Rejected.
- "Kerbside Dash" / "Kerb Dash": none; itch.io Courier Dash, Street Dash.
- "Slip Road Sprint": none; Slipstream Sprint (browser), Slip & Skid (Steam).
- Combined trade mark web search: no records for the four names; fuzzy near-misses only (ROADDASH LLC, US, roadside assistance apps).

## What could not be completed
- UK IPO register (search-trademark.service.gov.uk): host not reachable from this environment.
- USPTO trademark search: page loaded but returned no results data (script-driven).
- EUIPO eSearch: timed out.
- Therefore no formal register search was done for any of the five names. Search engine hits are not a clearance. App Store search was via web search of apps.apple.com pages, not the in-store search, so very new apps may be missing.
Action: run the register searches in docs/GROWTH.md §2.1 for the top two names before the user commits. Also note that registering a mark costs money, outside the £0 plan; unregistered use carries clash risk.

## Design reasoning
- Leaderboard count (22) follows GDD §5 "one per section and mode plus full-route boards"; Slip Away is per route because the mode drives a full route (GDD 4.8). Full-route boards only for r1 and r2 (r3, r4 have one section).
- Achievement total 680 of 1000 points, 24 of 100 allowed.
- Competitive features switched by one build constant matching producer decision; achievements stay in 9+ build.
- Live ops assumes no launch date, so weeks are relative. Event timings follow Apple's rules (events need review; submit 2 weeks ahead).
- Retention targets are my assumptions for a casual arcade driving game, not measured; revise after first real data.
- Competitor listing research (10 listings) is deferred to pre-launch (not requested at Concept).

## Open for the user
Pick a name; approve the plan; decide whether the in-game daily/weekly goals stay in a 9+ build (security-compliance to advise).
