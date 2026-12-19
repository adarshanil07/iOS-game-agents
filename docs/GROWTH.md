# Growth plan: Game Center, name, ASO, live ops
owner: growth-liveops · status: aligned with GDD and security answers (T-009, D-P03) · 2026-12-19
Sources: docs/BRIEF.md §10, §11, Producer decisions; docs/GDD.md §4.8, §5, §6.4, §6.5, §7b, §11; data/tuning/achievements.json, challenges.json, events.json, modes.json; docs/SECURITY.md rules 20-25 and §4a. Long research: docs/reports/T-004-growth-liveops.md.
Naming: the game's title is internal only ("Slip Away" is a working title and appears in no public text, no store draft and no permanent ID). The police-escape mode is **Shake the Tail**. Permanent Game Center ids contain neither the title nor "Shake the Tail" spelled out (SECURITY rule 23).

## 0. Ground rules
- £0 budget, no servers, no third-party SDKs. Everything uses Game Center (Apple-hosted), App Store Connect and on-device data.
- 13+ build ships first (D-P03). All competitive features sit behind **one feature switch** (section 1.1) so a 9+ build can remove them.
- Everything works signed out of Game Center: the game never blocks, nags or hides content.
- Honest marketing, no fake urgency, no spam. Notifications are opt-in and at most 1 a week (section 5.3).

## 1. Game Center

### 1.1 The one feature switch
`competitiveFeaturesEnabled` (Bool), a build-time constant (Info.plist / xcconfig value, read once at launch; no remote config, no server). Owner: platform-ui-engineer (code), architect (contract).
When **false** (9+ build, SECURITY §4a, D-P03): no leaderboards (submit or UI), no ranked toggle (all runs unranked), no Game Center challenges, no races, no Drive Together or party codes, no "Compete" entry, and **no "Competition"-type In-App Events or "board" copy** (`ev_launch` and `ev_a12_showdown` are not scheduled; designer to confirm how the calendar fills those weeks). In-game daily/weekly items are called **Goals**, never "Challenges", and have no ranking, sharing or friend ghosts; rewards are fixed. Local personal bests, solo ghosts, medals and achievements stay (achievements are not contests). Apple has not confirmed that Goals fall outside "contests"; if any ranking, comparison or sharing slips in, the build must answer Contests: Frequent (13+).
When **true** (13+): everything below, with in-game items called "Challenges".

### 1.2 Leaderboards (22 total, classic, best score, ranked runs only)
Ranked runs use equal tuning (`cars.json: rankedTuning`, D-08); cab and bus excluded; upgrades never apply. Coins cannot buy rank. Free Roam has none.

| Mode | Boards | IDs (reverse-DNS prefix set at T-003) | Metric | Sort |
|---|---|---|---|---|
| Time Trial, per section | 7 | `lb.tt.r1s1` `r1s2` `r2s1` `r2s2` `r2s3` `r3s1` `r4s1` | final time, ms (penalties included) | low to high |
| Time Trial, full route | 2 | `lb.tt.r1.full` `lb.tt.r2.full` (r3, r4 are single-section: no duplicate) | final time, ms | low to high |
| Shake the Tail (police escape), per route | 4 | `lb.st.r1` `lb.st.r2` `lb.st.r3` `lb.st.r4` (mode drives a full route, GDD 4.8) | points | high to low |
| Clean Licence, per section | 7 | `lb.cl.r1s1` ... `r4s1` | points | high to low |
| Clean Licence, full route | 2 | `lb.cl.r1.full` `lb.cl.r2.full` | points | high to low |

- **Display names:** "A406: Charlie Brown's Roundabout to Crooked Billet, Time Trial" (names from `data/levels/routes.json`, UK English). The place name is always written in full (SECURITY rule 23), only as a road/place label, never in the app name, subtitle, keywords or icon.
- **Recurring leaderboard (1):** `lb.weekly.featured`, a weekly board for the "featured section" (events.json `weeklyFeaturedBoard`), Time Trial metric, ranked runs only. **Period starts at launch day 00:00 UTC (a Tuesday), 7 days, so each occurrence matches one event week** (GDD 7b; not Monday). Gives fresh competition without a server. **Any reward depends only on the player's own result** (for example a bronze-or-better medal on the featured section), never on rank; it is fixed, free, shown in advance and never random (SECURITY rule 24).
- **Which power challenges:** challenges are enabled on the 9 Time Trial boards and the 9 Clean Licence boards (clear, bounded score, hard to dispute). Not on Shake the Tail (score depends on random heat spikes; weak fairness for a head-to-head).
- **Challenge flow:** after a ranked run the results screen offers "Challenge a friend" (system sheet). A received challenge opens the game on that section with the same fixed `trafficSeed`, ranked on. Time Trial is ideal: same traffic for everyone (GDD 4.8).
- **Submission rules:** submit only ranked, completed, plausibility-checked runs (min physical time per section, input sanity; R-06). Queue the score on device if offline or signed out and submit at next sign-in (Game Center rejects nothing stale; keep last 20 per board, best only).
- **Anti-cheat:** no server so client plausibility only (security-compliance R-06). Never show raw rank as a goal in marketing.

### 1.3 Achievements (24, 1000 points total; Game Center cap is 1000 points and 100 achievements)
GDD §6.5 defers to this section with one rule: **every achievement is triggered by a stat named in `challenges.json` or a medal.** This table matches `data/tuning/achievements.json` (ids, points, triggers). Hidden ones are the **2** marked H. Descriptions are UK English. Names must avoid famous marks (SECURITY rule 20).
**Names changed by D-P03 that the designer must mirror in `achievements.json`:** #5 "Slipped Away" to **"Clean Getaway"**; #14 "Houdini on Wheels" to **"Vanishing Act"**; #21 "Charlie's Champion" to **"North Circular Gold"**. Ids unchanged. (Ids such as `ach.first_escape` carry no mode or title name, so they are safe to keep, rule 23.)

Teach the game (easy, 5-10 points):
| # | ID | Name | Description | Trigger | Pts |
|---|---|---|---|---|---|
| 1 | ach.first_finish | First Lap | Finish your first section. | `sectionsFinished` >= 1 | 5 |
| 2 | ach.first_nearmiss | Near Thing | Get your first near miss. | `nearMisses` >= 1 | 5 |
| 3 | ach.chain_x2 | In the Flow | Reach a x2 chain. | `bestChainMultiplier` >= 2.0 | 10 |
| 4 | ach.clean_stretch | Tidy Driving | Drive 8 clean stretches in total. | `cleanStretches` >= 8 | 10 |
| 5 | ach.first_escape | Clean Getaway | Shake the Tail for the first time. | `escapes` >= 1 | 10 |
| 6 | ach.first_cl | By the Book | Finish a Clean Licence section. | `sectionsFinished` (mode cleanLicence) >= 1 | 10 |
| 7 | ach.first_medal | On the Podium | Win any medal. | any medal | 10 |

Mastery by mode (15-50):
| # | ID | Name | Description | Trigger | Pts |
|---|---|---|---|---|---|
| 8 | ach.nearmiss_100 | Needle Threader | Get 100 near misses. | `nearMisses` >= 100 | 20 |
| 9 | ach.nearmiss_1000 | Eye of the Needle | Get 1,000 near misses. | `nearMisses` >= 1000 | 40 |
| 10 | ach.chain_x5 | Unbroken | Reach a x5 chain. | `bestChainMultiplier` >= 5.0 | 40 |
| 11 | ach.speed_300 | Fast Lane | Spend 300 seconds above 70 mph. | `secondsAboveSpeedBonus` >= 300 | 20 |
| 12 | ach.heat_3 | Getting Warm | Reach heat 3. | `maxHeat` >= 3 | 15 |
| 13 | ach.heat_5 | Red Hot | Reach heat 5. | `maxHeat` >= 5 | 30 |
| 14 | ach.escapes_25 | Vanishing Act | Escape the police 25 times. | `escapes` >= 25 | 40 |
| 15 | ach.cl_cameras_50 | Camera Shy | Pass 50 cameras legally. | `camerasPassedLegally` >= 50 | 30 |
| 16 | ach.cl_spots_10 | Eagle Eyes | Spot 10 camera vans or unmarked cars. | `spots` >= 10 | 30 |
| 17 | ach.cl_zero_ticket | Spotless | Finish a Time Trial with no tickets. (id kept, X-5; it is a Time Trial achievement) | `finishesWithZeroTickets` >= 1 | 15 |

Collection, distance and variety:
| # | ID | Name | Description | Trigger | Pts |
|---|---|---|---|---|---|
| 18 | ach.distance_100k | Long Way Round | Drive 100 km in total. | `metresDriven` >= 100000 | 30 |
| 19 | ach.all_routes | Know the Ring Road | Finish a section on all 4 routes. | `routesFinished` >= 4 | 40 |
| 20 | ach.gold_any | Gold Standard | Win a gold medal. | `goldMedalsWon` >= 1 | 30 |
| 21 | ach.gold_all_r1 | North Circular Gold | Gold in both A406 sections. | gold held on r1s1 and r1s2 (any mode) | 60 |
| 22 | ach.gold_10 | Gold Rush | Win 10 gold medals. | `goldMedalsWon` >= 10 | 100 |

Hidden (H), small surprises that stay friendly:
| # | ID | Name | Description | Trigger | Pts |
|---|---|---|---|---|---|
| 23 | ach.h_bus | Top Deck (H) | Drive 5 km in the double-decker. | `metresDrivenByCar` key `decker` >= 5000, lifetime, any mode | 30 |
| 24 | ach.h_daily7 | Regular (H) | Collect all 7 days of the reward calendar. | calendar day 7 claimed (`calendarDaysClaimed`) | 50 |

Sum: 5+5+10+10+10+10+10 = 60; 20+40+40+20+15+30+40+30+30+15 = 280; 30+40+30+60+100 = 260; 30+50 = 80. Total 680 (under the 1000 cap, leaves 320 for later updates).
Rules: no achievement needs a real-money purchase, a leaderboard, signed-in friends or a specific car beyond the double-decker (23). Achievements work signed out (stored locally, reported when signed in).
Signed out: progress kept in the save; on first sign-in the game reports all earned ones silently, no spam banners.

### 1.4 Multiplayer activities (Drive Together; v1.x or later, design now)
- **Game Center activity definitions** (App Store Connect, free): `activity.race` ("Race a friend", 2 to 4 players, one section, host seed, equal tuning) and `activity.cruise` ("Cruise together", Free Roam on one route, up to 4). Each supports **party codes** so a friend can join from the Games app without being a Game Center friend. Verify the exact iOS 26+ API (GKGameActivity and party code handling) at build time against current Apple docs; this plan commits to the behaviour, not the call names.
- **No own servers** (BRIEF §10): Game Center real-time match. If a player drops, they become a ghost, the race continues (GDD 4.8).
- **Safety (13+ build, SECURITY rule 25):** needs an Online Safety Act scope check and a security-compliance review before it ships. No text or voice chat; aliases only for Game Center friends, others shown as "Driver 2/3/4"; no visible plates or liveries; system party codes expire with the lobby; max 4; host can remove; one-tap leave; no rewards or prompts for inviting; only inputs and positions sent. Hide the feature when `isMultiplayerGamingRestricted`; hide aliases when `isPersonalizedCommunicationRestricted`. Report is Apple's. Adding it later is a significant change (SECURITY §5 item 2).
- **Gated by** `competitiveFeaturesEnabled` and `progression.json: modeUnlocks.driveTogether`.
- **Needs:** deterministic sim (GDD) and a second-device test plan from qa-engineer.
- Signed out: the menu entry shows "Sign in to Game Center to race friends" (one line, no popups).

### 1.5 Signed-out and offline behaviour (acceptance criteria)
1. First launch never asks for Game Center sign-in. The first prompt (if any) is the system's, on the first ranked run, after the player toggles ranked on.
2. Signed out or offline: ranked toggle still works for local personal bests; results show "Not submitted: sign in to post to the leaderboard" once per session.
3. Scores, achievements and challenges received are queued and reported on next sign-in.
4. No feature except leaderboards, challenges, Drive Together depends on Game Center. Declining sign-in is remembered; never ask twice in a session.
5. Airplane mode test passes for every mode (qa-engineer).

### 1.6 Tasks to hand to the producer
- T-new-1 architect: `competitiveFeaturesEnabled` contract and a `GameCenterServing` protocol with a no-op implementation (offline/signed-out/9+ build).
- T-new-2 platform-ui-engineer: App Store Connect set-up list (22 boards `lb.tt.*`, `lb.cl.*`, `lb.st.*`, 1 recurring, 24 achievements of which 2 hidden, challenge flags, 2 activity definitions; ids are permanent, SECURITY rule 23), localised strings en-GB, achievement art 512x512 (art-audio; originals, £0).
- T-new-3 game-designer: copy the 3 renamed achievements into `achievements.json` (above); confirm `routesFinished` and `metresDrivenByCar` exist in `challenges.json`; confirm full-route boards exist.
- T-new-4 security-compliance: review section 6 questions.
- T-new-5 qa-engineer: signed-out, offline and switch-off test matrix.

## 2. Name shortlist (superseded: the user chose the internal working title "Slip Away", not public; store drafts use [TITLE]. Kept as fallback research. "Out of Sight" is rejected, SECURITY rule 20.)
Five original names, none close to "Lose Them". No real brand, police force or road-authority name. Search method and limits are in the report. **The official registers could not be queried by me** (UK IPO site unreachable, USPTO and EUIPO search pages are script-driven and returned no data), so the trade mark column is "web search found nothing, formal register search still required". Treat all as unverified until a human or security-compliance runs the three registers (free).

| # | Name | Chars | App Store similar titles | Trade mark (UK IPO / EUIPO / USPTO) | Notes |
|---|---|---|---|---|---|
| 1 | **Capital Weave** | 13 | None named this. Nearest: "Capital Fun!" (idle game), "Weave" (loom puzzle), unrelated genres | Web search: no hits. Registers: NOT COMPLETED | London ("the capital") plus weaving through traffic. Distinct. |
| 2 | Ringroad Rush | 13 | None exact. Near: "Road Rush Puzzle", "Wrong Way Rush!", "Road Rush Racer" (MS Store), crowded "Rush" space | Web: no hits. Registers: NOT COMPLETED | Crowded "Rush" naming; weak. |
| 3 | Flyover Dash | 12 | None exact. Near: "Fly Over 3D", "Dive Dash", "Flap 'n' Dash" | Web: no hits. Registers: NOT COMPLETED | Could read as a flying game. |
| 4 | Kerbside Dash | 13 | None found (itch.io: "Courier Dash", "Street Dash") | Web: no hits. Registers: NOT COMPLETED | Uses UK spelling "kerb"; US players may misread. |
| 5 | Slip Road Sprint | 16 | None exact. Near: "Slipstream Sprint" (browser), "Slip & Skid" (Steam) | Web: no hits. Registers: NOT COMPLETED | Clear UK road term; long. |

Rejected on search: "Roundabout Run" (existing driving game, 4+, developer Olena Kalynychenko, and "Roundabouts!" by Full Fat Productions), "Close Call London" (near "Escape: Close Call" car-chase game by Tarboosh), "Rush Hour Getaway" (Rush Hour is a film/puzzle franchise), "Close Shave" (Aardman film title), "Weave Them" (too close to "Lose Them").

**Recommendation: Capital Weave.** Short, memorable, says London + the core verb, fits the near-miss loop, no clash found, and leaves the subtitle for "London" and "traffic". Second choice: Slip Road Sprint.
Before the user commits: run the free searches in section 2.1 on the top two and record the date and result in `docs/store/name-check.md`.

### 2.1 Register checks to run (free, human or security-compliance)
- UK IPO: https://www.gov.uk/search-for-trademark , classes 9 (software), 41 (games), exact and similar.
- EUIPO: https://euipo.europa.eu/eSearch/ , same classes.
- USPTO: https://tmsearch.uspto.gov/ , same classes. Also WIPO Global Brand Database as a one-stop check.
- App Store: search the exact name in the UK, US, and 2 more storefronts; check "Capital Weave" in Google Play too.
Registering a trade mark costs money (UK about 170 pounds): not in the £0 plan; note the risk in the report.

## 3. ASO notes (details and drafts in docs/store/)
- Name: [TITLE] (not public; no store text uses the working title until clearance and user approval, SECURITY rule 20). Subtitle and keywords: see docs/store/listing-draft.md.
- First 3 screenshots = the core loop: weaving past traffic, a near-miss chain score pop, the police escape (Shake the Tail). Real gameplay only, 4+ suitable art (rule 22).
- Honest claims only: "real London roads" only for the roads we actually ship (A406, A12, A13, M11 section). No text that encourages real-world speeding or evasion (rule 21).
- "Charlie Brown's Roundabout" never appears in name, subtitle, keywords, icon or event card titles.
- Add UK-first localisation (en-GB primary), en-US second.
- Age rating answers per docs/SECURITY.md §4a (13+: Contests frequent; a 9+ build with the switch off may answer None only under the §4a conditions). Games app prominence needs Game Center enabled and the app set up with leaderboards, achievements: done in section 1.

## 4. Metrics (no third-party analytics: App Store Connect + on-device)
| Metric | Where | Target (healthy casual driving game, assumption) | If worse |
|---|---|---|---|
| Day 1 / 7 / 30 retention | ASC Analytics (opted-in users only) | 35 to 40% / 12 to 15% / 4 to 6% | D1 low: review first 60 s (tutorial.json); D7 low: add an event, shorten unlock path |
| Avg session length | ASC | 8 to 12 min (a 15-min session must not heat the phone) | Under 5: sections too punishing; over 20: check heat/battery |
| Event page views to opens | ASC In-App Event metrics | opens >= 8% of views | Rework card text and art |
| Event participation | on-device counter (shown only to the player); aggregate via ASC event "opens" | n/a | n/a |
| Crashes, hangs | Xcode Organizer | 99.5% crash-free | Pause events, hotfix |
| Rating | ASC | 4.3+ | Review feedback |
Decision rules: if D7 under 8% after 3 weeks, swap the next event for a content drop (new cosmetics, easier section medals); if event opens under 4% twice, change event type; if rating falls under 4.0, freeze events and fix.
Coordinate with monetization-strategist: no coin-pack or remove-ads promo inside the first 3 days of an event; events never sell time-limited items. Events offer free fixed rewards only.

## 5. First 90 days live ops (L = launch week; calendar dates assigned when the launch date is known)
### 5.1 How it works offline and at £0
- In-App Events are created free in App Store Connect; each needs an approved submission, so submit at least 2 weeks ahead. Max 10 live events at once, event listed up to 14 days before start.
- Event content is **data shipped inside the app**, switched on by the device date from a bundled `data/tuning/events.json` (owner game-designer, 91 days at launch, extended by one small update at about day 45; one event active at a time; day 0 = launch day, a Tuesday). Event modifiers never apply to ranked runs. Wrong device clock only moves cosmetic availability; ranks are unaffected (boards are Game Center side).
- Deep link: each event card opens the game at the right mode and section (URL scheme or universal link; platform-ui-engineer).
- No server, no push promotion. Event cards, the Games app and the in-game home banner are the channels.
- Rewards: fixed Coins and paint colours, shown on the card with the threshold and end date in the player's local time ("Ends Monday", no ticking countdown). Earned by the player's own threshold, **never by rank**. Never random, never paid, never expiring items that can only be bought; event paints return later in normal play (SECURITY rule 24).

### 5.2 Calendar (13 weeks; each event is 1 to 2 weeks, ~1 live at a time)
| Weeks | Event (App Store type) | Card title (30) / short text (50-ish) | What changes in game (data only) |
|---|---|---|---|
| 1 to 2 | `ev_launch` (Competition; 13+ build only) | "North Circular Challenge" / "Beat the A406 time trial and climb the board." | Featured section r1s1 on `lb.weekly.featured`; reward 500 Coins + "Launch Blue" paint (`paint_launch_blue`) for a bronze-or-better medal on r1s1, own result only |
| 3 to 4 | `ev_clean_licence` (Challenge) | "Clean Licence Fortnight" / "Finish a section with no offences. Spot every van." | Pins weekly `w_cl_finish_3`; spotted van and unmarked points x2 |
| 5 | `ev_fresh_paint` (Major update) | "Fresh Paint" / "Four new paint colours for every car." | Paints unlocked by finishing 1, 3, 5, 8 sections during the week |
| 6 to 7 | `ev_heavy_traffic` (Special event) | "Heavy Traffic Week" / "More cars, more near misses." | Traffic density x1.2 (unranked only); near-miss goal targets x1.5 |
| 8 to 9 | `ev_a12_showdown` (Competition; 13+ build only) | "A12 Showdown" / "Race the A12 from Redbridge to Mile End." | Featured board `lb.tt.r2.full`; 750 Coins for finishing any A12 section (own result; locked-player text "The A12 unlocks at level 6.") |
| 10 | `ev_bank_holiday` (Special event) | "Bank Holiday Drive" / "Free Roam rewards: bonus distance Coins." | Free Roam Coins x1.5; plate frame `frame_day_out` for 5 km in Free Roam |
| 11 to 12 | `ev_escape_week` (Challenge) | "Escape Week" / "Shake the Tail: reach heat 5 and get away." | Pins `w_heat_5` and `d_escape_2`; escape bonus per heat x1.5 |
| 13 | `ev_three_months` (Premiere) | "Three Months on the Road" / "Thanks for driving: free colour for everyone." | `paint_milestone` for anyone who finishes or quits a run that week |
The table mirrors `data/tuning/events.json` (source of truth for numbers). In the 9+ build the two Competition events are not scheduled (section 1.1).
Dates: with L = launch Tuesday, week n runs from L + (n-1)*7 days. Fill the calendar when the date is fixed; align seasonal items to real UK bank holidays and school holidays then. No real events or brands in cards.

### 5.3 Notifications
Per SECURITY rule 24: local only, opt-in after the player has used the game 3 times, asked once with a clear reason and an equal-weight "Not now". At most 1 a week, none 21:00-08:00 local, per-type toggles in Settings, calendar reminder off by default. Only for event start. Banned wording: streak or loss ("don't lose"), "hurry", "last chance", "only X left", ticking countdowns, guilt, friend comparison, any shop, coin-pack or ad mention.

### 5.4 Content updates that are mostly data
New daily and weekly pool entries, paints, plate frames, medal retuning, seed variants (new `trafficSeed` per section for a "second layout"), event config. Code changes only for new mechanics. Each ships via a normal update; ASC Custom Product Pages for A/B (docs/store).

## 6. Security questions: answered (T-008, D-P03)
1. Goals vs contests: on security's reading Goals are not contests if unranked, unshared, called "Goals" (§4a). Unconfirmed by Apple.
2. Weekly board reward: fixed, free, own-result only, never by rank (rule 24).
3. Party codes: rule 25 safeguards, Online Safety Act check before shipping.
4. Notification and card wording: rule 24 ban list applied in 5.3.
5. Achievement names: renamed per D-P03; still needs a security-compliance look at the three new names (Clean Getaway, Vanishing Act, North Circular Gold).
