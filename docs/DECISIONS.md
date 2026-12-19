# Decisions
owner: technical-architect (tech) and producer (scope). Newest first.

## 2026-12-19 · D-P04 Concept checkpoint approved (producer, delegated)
Approved docs/GDD.md, docs/MONETIZATION.md, docs/GROWTH.md and docs/SECURITY.md (T-001 to T-011) with the recommended defaults: sections at 1:1 scale, M11 J5 southbound, Shake the Tail, 13+ with competitive switch, spin-off shops, 7-day calendar, no ATT, AdMob behind the R-01 hard stop, Slip Away as internal working title only. Still open (not blocking Foundation): T-012 achievement renames and 9+ event fill; map data marked verified:false needs a map-data check before art; trade mark searches by the user before any public use of a name; lawyer questions R-03, R-04, Drive Together Online Safety Act (pre-launch).

## 2026-12-19 · D-P03 Cross-document differences resolved (producer, delegated)
From GDD §11 and T-008:
- Leaderboard ids use `lb.st.*` (Shake the Tail), per security T-008; no id contains the working title.
- Achievement "Slipped Away" renamed "Clean Getaway"; "Charlie's Champion" and "Houdini on Wheels" renamed (Peanuts/HOUDINI marks); launch event is "North Circular Challenge". Real place name "Charlie Brown's Roundabout" stays as a place name only.
- Competitive switch: 13+ build has Game Center challenges and leaderboards on. A 9+ build turns off leaderboards, Game Center challenges and races; in-game daily/weekly items are called "Goals" with no ranking, sharing or friend ghosts, and there are no competition events (SECURITY §4a).
- Weekly board period starts at launch day 00:00 UTC (GDD 7b), not Monday.
- Hidden achievements: the 2 marked H. Double-decker achievement: "Drive 5 km in the double-decker" in any mode.
- Weekly rewards depend only on the player's own result, never on rank.
- MONETIZATION follows the user decisions (13+, no ATT, Shake the Tail) and the starter-pack car is The Zing.
- Economy differences under 5% (X-11) accepted; tuning JSON is the source of truth.

## 2026-12-19 · D-P02 Repo stays public; push after each milestone (user)
The user chose to keep github.com/adarshanil07/ios-game-agents public and to push after each milestone. TfL key lives in the macOS Keychain (service `tfl-app-key`), never in git; agents never print or read it, only the map import script uses it.

## 2026-12-19 · D-P01 User delegates checkpoint approvals overnight (producer)
The user asked the producer to approve all checkpoints using the recommended defaults, log each decision here, and not stop to ask. Scope: GDD, MONETIZATION, GROWTH, ARCHITECTURE, police and car designs, shop list, Charlie Brown's screenshot. Not covered: any App Store / TestFlight upload or submission, purchases, account sign-ups, trade mark filings, changing repo visibility. Every decision below marked "(delegated)" can be reopened by the user.

