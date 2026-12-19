# T-008 Compliance answers for the growth plan
owner: security-compliance · 2026-12-19 · inputs: docs/GROWTH.md §1, §5, §6; docs/BRIEF.md producer decisions (names, TfL); data/tuning/economy.json (calendar).
I flag legal risk; I am not a lawyer. Items marked **ask a lawyer** need one before launch.

---

## A. The five questions in GROWTH §6

### Q1. Do in-game daily/weekly goals count as "contests" for the age rating?

Apple's current definition (App Store Connect help, age ratings values and definitions):
> **Contests:** "Events that allow users to compete with one another for rankings, rewards, or the achievement of personal goals. May include: skill-based competitions, trivia quizzes, or sport or fitness contests."
> Infrequent contests are listed under **4+**; Frequent contests under **13+**. Apple does not define "frequent".

**My reading:** the definition is anchored on users competing **with one another**. "Personal goals" are covered when players compete with each other to reach them (e.g. a shared fitness challenge). Single-player daily/weekly goals that are never ranked, compared or shared are **not contests**. This is a reading, not an Apple ruling. If App Review disagrees, the goals would be daily, so "Frequent", so 13+.

**13+ build (competitive switch on):** the answer is **Contests: Frequent** anyway (22 leaderboards, a weekly recurring board, Game Center challenges, "Competition" In-App Events). The goals question makes no difference. Keep §4a as written.

**9+ build (switch off):** answer **Contests: None**. That holds only if all of these are true. Otherwise answer Frequent, which gives 13+:
1. No leaderboard, rank, percentile, "beat a friend", Game Center challenge, party race or share-your-result on any goal, medal or personal best.
2. Ghosts in the 9+ build are the player's own only. A friend's ghost is head-to-head competition.
3. UI and store copy call them **"Goals"** (or "Jobs"), not "Challenges" or "Competition". The 9+ build has no In-App Events of type "Competition" and no "climb the board" copy.
4. Rewards stay fixed and shown in advance (rule 18).
- Apple 2.3.6 asks for honest answers. A mis-rating gets the build rejected (or re-rated) and can draw regulator interest. Under-rating does not get the account banned, but don't gamble on it: if any of 1-4 slips, answer Frequent.
- Moving 13+ to 9+ after launch is still significant change item 1 (§5 of SECURITY.md).

### Q2. Recurring weekly leaderboard with a fixed reward: UK contest or promotion issues?

**Low risk if the reward depends on the player's own result, not on rank.** GROWTH already does this ("reward 500 Coins + paint for a bronze finish"). Entry is free and the result depends on skill, so it is not a lottery (Gambling Act 2005 s.14 needs payment and chance). Coins have no cash value.

**Conditions:**
1. **Never give rewards for rank** (top 10, top 1%, winner) in v1. A rank-based prize makes it a prize competition. That brings in Apple 5.3.1 (the developer must sponsor it) and 5.3.2 (official rules in the app, saying Apple is not a sponsor or involved), and CAP Code prize-promotion rules (significant conditions before entry, closing date, care with under-16s). We also cannot pick winners reliably without a server: forged scores from jailbroken devices (R-06).
2. Event cards and the home banner are promotional marketing under the CAP Code and the DMCC Act 2024. Show the threshold ("Finish r1s1 in bronze time or better") and the end date **in the player's local time**. The reset is Monday 00:00 UTC, which is 01:00 in the UK during summer time.
3. The reward must be free with no strings attached. No purchase, no ad and no Game Center sign-in may be needed to earn it. If a rewarded ad can double it (economy.json `rewardedAdHooks`), the card must say so plainly, and the base reward must not be shrunk to make the ad look necessary.
4. No false urgency. DMCC Act 2024 Sch. 20 bans saying a product is available only for a very limited time when that is false. It also bans direct exhortations to children to buy. Event-only paints are fine only if that is true. Better: **event paints come back later through normal play**, which also removes FOMO pressure on children.
5. The weekly board is a contest for the age rating (already counted: 13+).
- EU: the same reasoning applies (free entry, skill, no cash value). If rank prizes ever arrive, **ask a lawyer** country by country before shipping.

### Q3. Party codes with unknown players (13+ build): extra safeguarding?

Drive Together is planned for v1.x. Adding it after launch is significant change item 2.
- **UK Online Safety Act:** Ofcom's gaming guidance (14 Oct 2025) treats features that connect users to each other, "including strangers", as user-to-user features. Party codes get shared publicly (Discord, TikTok), so strangers will join. Ofcom does not say whether no-chat, no-UGC multiplayer is in scope. **Ask a lawyer before Drive Together ships.** If it is in scope, we must document an illegal-content risk assessment, a children's access assessment and a children's risk assessment. They are free to do but take time.
- **Safeguards to build in (spec for architect / platform-ui-engineer):**
  1. Read `GKLocalPlayer.local.isMultiplayerGamingRestricted`. When it is true (Screen Time), hide Drive Together and show a neutral line, not a nag to change settings.
  2. Read `isPersonalizedCommunicationRestricted`. When it is true, show no other player's alias.
  3. Children's Code default: show Game Center aliases only for the player's Game Center friends. Show everyone else as "Driver 2/3/4". Aliases are free text written by users.
  4. No free text anywhere in multiplayer: no lobby names, no custom plates or liveries visible to others (rule 13), no emotes with text, no voice.
  5. Codes are system-generated, single-session and expire when the host closes the lobby. Max 4 players. The host can remove a player. One tap to leave.
  6. No reward, achievement or prompt for inviting or sharing codes. No "invite more players" nudges.
  7. Only inputs and positions go over the network. No location, no device data.
  8. Point "Report a player" to Apple's Game Center report flow, and say so in the privacy summary.
- Age rating: with no chat the answer stays "Messaging and Chat: None" and "UGC: None". Aliases are Apple's. Re-answer if any of points 3-4 changes.

### Q4. Notification and event-banner wording (Children's Code, no nudges)

The plan is sound: opt-in after 3 sessions, asked once, at most 1 a week, local only, and a missed calendar day pauses instead of resetting (`economy.json: missedDayResets: false`). Wording rules (rule 24 in SECURITY.md):
- **Allowed templates:** "Heavy Traffic Week has started." · "Day 4 of your reward calendar is ready." · "A new event is live: Clean Licence Fortnight."
- **Banned:** streak or loss language ("don't lose", "you'll miss out"), "hurry", "last chance", "only X hours left", ticking countdown timers on cards or banners (show "Ends Monday" instead), "we miss you" or guilt text, friend comparison ("Sam beat your time"), any mention of the shop, coin packs or ads in a notification.
- The calendar reminder defaults to **off**. No notifications 21:00-08:00 local. A Settings toggle per notification type (also Apple 4.5.4 opt-out, applied to local notifications as good practice).
- The pre-prompt before the system permission dialog gives "Not now" the same size and weight as "Yes" (ICO standard 13).
- **Event card fixes:**
  - "Charlie Brown's Challenge" must change (see Q5): e.g. **"A406 Launch Challenge"**.
  - "Beat the A406 time trial and climb the board.": ok in the 13+ build. The 9+ build must not use "board".
  - "Escape Week / Reach heat 5 and slip away.": ok. Keep it fictional (rule 21) and use the mode name "Shake the Tail" in any card that names the mode.
  - All other cards: ok.

### Q5. Achievement names: trade marks or slogans?

The web search found no conflict that blocks use. Achievement names are used descriptively, not as a brand, so risk is low. I could not query the registers directly. Two names to change, one rename for consistency:

| Name | Finding | Verdict |
|---|---|---|
| **Charlie's Champion** (and event "Charlie Brown's Challenge") | CHARLIE BROWN is a Peanuts Worldwide mark, live in the US and covering electronic games (US reg. 5214344). The real roundabout name is fine as a **place name** written in full ("Charlie Brown's Roundabout") in route and leaderboard names. Shortened to "Charlie Brown's" or "Charlie's" it reads as a character reference. | **Change.** Suggest "North Circular Champion". Never use the place name in the app name, subtitle, keywords or icon, never pair it with Peanuts-style art, never shorten it. |
| **Houdini on Wheels** | HOUDINI is a live US class 9 software mark (Side Effects Software, reg. 2157135). It is also a famous person's name. | **Change** (avoidable): "Vanishing Act" or "Escape Artist". |
| Slipped Away | Echoes the working title. | ok |
| Eye of the Needle, Unbroken, Long Way Round, Gold Rush, Top Deck | Book, film or TV titles and an unrelated travel brand. Ordinary phrases, used descriptively. | ok (low) |
| First Lap, Near Thing, In the Flow, Tidy Driving, By the Book, On the Podium, Needle Threader, Fast Lane, Getting Warm, Red Hot, Camera Shy, Eagle Eyes, Spotless, Know the Ring Road, Gold Standard, Regular | Ordinary English phrases | ok |

**Also fix before anything is created in App Store Connect:** GROWTH §1.2 still calls the police-escape boards "Slip Away" with IDs `lb.sa.r1`-`r4`. The mode is now **Shake the Tail** (BRIEF, 2026-12-19). Leaderboard and achievement IDs are permanent in App Store Connect, so rename them to `lb.st.*` before setup. Keep every permanent ID neutral: no game title in bundle ID, leaderboard, achievement, IAP product or activity IDs (rule 23).

---

## B. Working title "Slip Away": risk and clearance

**What I found today (App Store search API, GB and US storefronts):**
- The 2016 Nanovation game "Slip Away" (id1103278932) **is no longer listed** in either storefront (lookup returns nothing, page 404).
- **New: "SlipAway: Sneak Out Puzzle"**, a game (Puzzle, 4+, IAP £1.99-£79.99) by Sertac YILDIRIM. v1.0 came out 18 Oct 2026 and v1.0.2 on 11 Nov 2026. Theme: sneaking guests out of a party unseen. **This is a live, actively updated game with the same name and an "escape" theme.**
- "SlipAway: Escape Call & Safety", a utility app (Aug 2026).
- Web search for SLIPAWAY / SLIP AWAY trade marks filed in 2026 found nothing. The old US marks are dead (T-006). The registers themselves still have **not** been searched.

**Risk: medium-high, and higher than at T-006.** A live game called SlipAway, two months old, means:
1. App Review can reject the name (2.3.7 "unique app name", 4.1 copycat, 5.2.1 "misleading... names").
2. The other developer may already have unregistered rights (UK passing off) or a pending filing we can't see yet. Filings take weeks to show up.
3. Search confusion: players looking for us find their game, and the reverse.

**My recommendation:** keep "Slip Away" **internal only** and choose the public name before any external use. GROWTH §2 has "Capital Weave" ready to clear. If the user still wants "Slip Away" publicly after the register checks, **ask a lawyer** first.

**What counts as public use, and what must happen before each:**

| Step | Public? | Before it |
|---|---|---|
| Internal docs, code comments, internal TestFlight (team only) | No | Nothing. Allowed now. |
| **Bundle ID, Game Center / IAP / activity IDs** | Permanent | Never contain the title. Use neutral IDs (rule 23). |
| **App Store Connect app record name** | Not shown publicly before release, but it claims the name on the App Store and appears in TestFlight | Prefer to create the record under the cleared name. If the record is needed earlier (T-003 Game Center / StoreKit sandbox), "Slip Away" is acceptable **only** as a placeholder. Rename it before any external TestFlight or submission (the name can be changed with a new version before release). |
| **External TestFlight** (public link or invited testers) | **Yes** (the name is shown to outsiders and goes through Beta App Review) | Full clearance below, plus user approval |
| Store listing, screenshots, In-App Events, website, social posts, press | Yes | Full clearance below, plus user approval (CLAUDE.md human checkpoint) |

**Full clearance checklist** (record the date, terms searched and a screenshot of each in `docs/store/name-check.md`, then I sign off):
1. App Store: exact name and variants ("Slip Away", "SlipAway", "Slip-Away") in the GB, US, IE, AU, CA, DE and FR storefronts. Also Google Play, Steam, itch.io, Roblox.
2. **UK IPO** (free), https://www.gov.uk/search-for-trademark:
   1. Choose "Search for a trade mark", then search by word or phrase.
   2. Enter `slip away`, then again `slipaway`. Use the "similar" matching option if offered.
   3. Filter classes **9** (game software), **28** (games, handheld game devices) and **41** (entertainment, online games).
   4. Include filed / pending and registered. The UK register also shows international (WO) designations and UK marks cloned from EU marks.
   5. Open every live hit and read its goods and services. A live mark covering games or entertainment is a stop.
3. **EUIPO** (free): https://euipo.europa.eu/eSearch/ (EU marks), plus **TMview** https://www.tmdn.org/tmview/ (EU and national offices in one search).
   1. Use the advanced search, word element `*slip*away*`.
   2. Nice classes 9, 28, 41. Status: filed, registered.
   3. Read each live hit's goods.
4. **USPTO** (free), https://tmsearch.uspto.gov/:
   1. Search `slip away`, then `slipaway`, and set the filter to **Live**.
   2. Check classes 009, 028 and 041. Read the goods: "downloadable game software", "video games", "entertainment services, namely providing online games".
5. **WIPO Global Brand Database**, https://branddb.wipo.int/: same terms, to catch Madrid filings not yet visible nationally.
6. Re-check the App Store just before external TestFlight and again before submission. New apps appear all the time.
7. Decision: no live same-class mark **and** no live game with a confusingly similar name means ok. Otherwise pick another name. The SlipAway puzzle game already fails the second test unless the user accepts the risk on legal advice.
8. Registering our own mark costs money (UK IPO from £170 for one class online). That is not in the £0 plan. Without registration we have no protection if someone copies us. Note it; the user decides.

---

## C. TfL open data (user will register a free account)

**Licence text** (TfL Transport Data Service licence, OGL v2.0 with TfL amendments; read from the archived copy of 2026-11-28 because the live page loads by script):
- **Attribution, exact wording (both required wherever we copy, publish, distribute or adapt the data):**
  - `Powered by TfL Open Data`
  - `Contains OS data © Crown copyright and database rights 2016' and Geomni UK Map data © and database rights [2019]`. The licence page punctuates it like this; we display `Contains OS data © Crown copyright and database rights 2016 and Geomni UK Map data © and database rights [2019]`.
  - Already in SECURITY.md rule 5. It goes on the splash/About credits and in a CREDITS.md row per layer (source URL, extract date).
- **Bundling and caching:** the licence grants "copy, publish, distribute and transmit", "adapt" and "exploit ... commercially ... by including it in Your own product or application". It has **no caching, refresh-interval or offline-copy clause**. Bundling derived geometry (box junction, bus lane and signal positions baked into level files) is allowed, with attribution.
- **Catches to manage:**
  1. "This Licence shall apply from the date of registration and shall continue for the period the Information is provided to You or You breach the Licence". It also gives no "rights to use the Information after this Licence has ended". If TfL withdraws a dataset or we breach a term, shipping that data in later builds may no longer be licensed. **Mitigation:** keep every TfL-derived layer in its own file (rule 4 already) so an update can drop it. Prefer the ArcGIS hub layers that are published under the **plain Open Government Licence** (Bus Lanes, Traffic Signals), which has no such end clause. Record which licence each layer came under in CREDITS.
  2. TfL "may at any time revise this Licence without notice". Re-read it at every release audit (added to the SECURITY.md §4 tracker).
  3. Up to 500 calls per minute per feed. Accurate registration details. No scraping of the Oyster, Congestion Charging or Santander Cycles sites. Follow TfL branding guidelines: no roundel or marks (rule 7).
  4. Non-endorsement: nothing may suggest TfL endorses the game. "Powered by TfL Open Data" in the credits is the only TfL wording. Never put "TfL" or "official" in the store listing or marketing.
- **The key:**
  - The **app never calls TfL at runtime** (offline game, no network data flow). The key is used only by the offline map pipeline on the user's Mac, so it can never go in the app bundle.
  - Store it in an environment variable loaded from a git-ignored file. `.env.tfl` is already covered by the `.gitignore` pattern `.env*`, and agents cannot read `.env*` files. The macOS Keychain is a good alternative.
  - Pipeline scripts must read it from the environment and must not echo or log it.
  - TfL keys travel in the URL query string (`app_key=`), so cached raw responses, logs and recorded source URLs must have the key **stripped** before they are written under `data/` or `docs/`.
  - The ArcGIS hub downloads need no key at all. Prefer them.
  - `git log -p` scanned today: no key or secret in history.
  - Registration is the user's own data given to TfL under TfL's privacy policy. It is the user's action, and the user has decided to do it (R-13 closed for the decision; the licence catches stay open).

---

## D. Actions by owner
- **growth-liveops:**
  - Rename "Charlie's Champion" and "Houdini on Wheels".
  - Retitle the launch event.
  - Rename police-escape board IDs to `lb.st.*`.
  - In the 9+ variant, use "Goals" wording and no Competition events.
  - Apply notification rule 24.
  - Event rewards threshold-based only, end date in local time, event paints return later.
- **technical-architect / platform-ui-engineer:**
  - Neutral permanent IDs (rule 23).
  - Multiplayer safeguards 1-8 (rule 25) when Drive Together is specced.
  - Notification settings toggles and quiet hours.
- **producer:** consider adding `secrets/` and `*.local.xcconfig` to `.gitignore` (outside my paths).
- **user:**
  - Run the name clearance in section B before any external TestFlight or listing. Strongly consider a different public name.
  - Register with TfL with accurate details and keep the key in `.env.tfl` or the Keychain.
  - **Ask a lawyer:** Online Safety Act scope before Drive Together; public use of "Slip Away" if you keep it.

## Sources
- Apple age rating definitions: https://developer.apple.com/help/app-store-connect/reference/app-information/age-ratings-values-and-definitions/
- Apple App Review Guidelines (last updated 2026-10-16; 2.3.6, 2.3.7, 4.1, 4.5.4, 5.2.1, 5.3.1, 5.3.2): https://developer.apple.com/app-store/review/guidelines/
- SlipAway: Sneak Out Puzzle: https://apps.apple.com/gb/app/slipaway-sneak-out-puzzle/id6816737246
- SlipAway: Escape Call & Safety: https://apps.apple.com/gb/app/slipaway-escape-call-safety/id6795985463
- Former Slip Away listing (now 404): https://apps.apple.com/us/app/slip-away/id1103278932
- TfL Transport Data Service licence: https://tfl.gov.uk/corporate/terms-and-conditions/transport-data-service (archived 2026-11-28: http://web.archive.org/web/20261128134318/https://tfl.gov.uk/corporate/terms-and-conditions/transport-data-service)
- Ofcom, Online Safety Act and gaming (14 Oct 2025): https://www.ofcom.org.uk/online-safety/the-online-safety-act-and-gaming-know-the-risks-know-the-rules-know-how-to-comply
- ICO Children's Code standard 13, nudge techniques: https://ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/childrens-information/childrens-code-guidance-and-resources/age-appropriate-design-a-code-of-practice-for-online-services/13-nudge-techniques/
- ASA/CAP, promotional marketing competitions: https://www.asa.org.uk/advice-online/promotional-marketing-competitions.html · children and promotions: https://asa.org.uk/advice-online/children-promotional-marketing.html
- Gambling Act 2005 s.14 (lottery): https://www.legislation.gov.uk/ukpga/2005/19/section/14
- DMCC Act 2024 Sch. 20 (banned practices): https://www.legislation.gov.uk/ukpga/2024/13/schedule/20
- GameKit GKLocalPlayer: https://developer.apple.com/documentation/gamekit/gklocalplayer
- CHARLIE BROWN US reg. 5214344: https://tsdr.uspto.gov/statusview/rn5214344
- HOUDINI US reg. 2157135 (Side Effects Software): https://trademarks.justia.com/746/83/houdini-74683775.html
- UK IPO search: https://www.gov.uk/search-for-trademark · EUIPO eSearch: https://euipo.europa.eu/eSearch/ · TMview: https://www.tmdn.org/tmview/ · USPTO: https://tmsearch.uspto.gov/ · WIPO: https://branddb.wipo.int/
