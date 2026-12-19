# T-009 growth alignment report
owner: growth-liveops · 2026-12-19

X items resolved in docs/GROWTH.md: X-1 (lb.st.* ids, Shake the Tail, Escape Week text), X-2 (Clean Getaway), X-3 (2 hidden), X-4 (double-decker text), X-5 (id kept, noted), X-6 (North Circular Challenge; two achievements renamed), X-7 (weekly period from launch day 00:00 UTC), X-8 (9+ switch per SECURITY §4a, "Goals" wording, no Competition events).

## Names the designer must mirror in data/tuning/achievements.json (ids unchanged)
| id | old | new |
|---|---|---|
| ach.first_escape | Slipped Away | Clean Getaway (description: "Shake the Tail for the first time.") |
| ach.escapes_25 | Houdini on Wheels | Vanishing Act |
| ach.gold_all_r1 | Charlie's Champion | North Circular Gold |

Other achievements already match the JSON (24, 680 points, 2 hidden).

## Flags
- 9+ build: ev_launch and ev_a12_showdown are Competition events; GROWTH says they are not scheduled. Designer to decide the weeks' filler (events.json).
- events.json `weeklyFeaturedBoard` reward text: the weekly board reward must stay own-result only.
- Leaderboard ids `lb.tt.*` and `lb.cl.*` contain mode abbreviations, `lb.st.*` per D-P03; rule 23 wants neutral ids. Accepted, but ids are permanent; platform-ui-engineer should confirm before App Store Connect set-up.
- docs/store/listing-draft.md now uses [TITLE]. Competitor research (10 listings) still not done.
