# Security and compliance
owner: security-compliance. Threat model, data collected, privacy manifest answers, and open risks.
Last review: 2026-12-20 (T-055: `7450c91` approved for internal TestFlight only; open items B1-B9 in `docs/reports/T-055-security-compliance.md`). Before that: 2026-12-19 (T-003: architecture, starter project, map pipeline; T-012 names). Earlier: T-008, T-006, T-005. Long notes and sources: `docs/reports/T-003-security-compliance.md`, `docs/reports/T-005-security-compliance.md`, `docs/reports/T-006-security-compliance.md`, `docs/reports/T-008-security-compliance.md`.
I flag legal risk; I am not a lawyer. "Ask a lawyer" items are listed under Open risks.

## 1. Verdicts on the brief (T-005)

| # | Item | Verdict | Key conditions (details in the T-005 report) |
|---|---|---|---|
| 1 | OpenStreetMap data (ODbL) | ok-with-conditions | Credit on splash + About + CREDITS. The game is a Produced Work. Our processed road files are a Derivative Database: keep them separate from proprietary data, keep manual fixes in patch files, and offer extract + script + patches on request (ODbL 4.6). |
| 2 | UK road signs (OGL) | ok-with-conditions | Reproduce accurately with real meanings and values. Crown copyright + OGL v3.0 statement. No crests, logos or roundels (not covered by OGL). |
| 3 | Mapillary / Wikimedia Commons | ok-with-conditions | CC BY-SA and Mapillary: **reference only, no pixels in the game**. Textures only from CC0, CC BY, OGL, PD or our own work. No 2D artwork (murals, logos, posters) copied from photos. |
| 4 | Real camera positions | ok-with-conditions | Only from OSM. No FOI-withheld or commercial camera databases. Missing cameras placed as fiction. No device location, no real-world alert use, no marketing of real camera knowledge. |
| 5 | Fictional cars | ok-with-conditions | Per-car checklist (report §5) and user approval. EU law now covers virtual products, so cars must give a different overall impression from any real model. |
| 6 | Fictional police force | ok-with-conditions | Own name, crest and chequer layout. No Met names, no crown or Brunswick star, no Met layout copy. User approval with checklist (report §6). |
| 7 | Shops (user decision 2026-12-19, T-006): **every shop, chain or independent, is a spin-off** | ok-with-conditions | Same building, shopfront layout, shop type and colour feel; original name and logo; no real shop names anywhere in the shipped app, so no owner permission. Per-shop checklist: rules 10-11b. Replaces T-005 rows 7a/7b. |
| 8 | Ads, ATT, Children's Code, COPPA, GDPR, Kids category, privacy manifest | ok-with-conditions | Child treatment for all players. **No ATT prompt (user decision 2026-12-19)**, so the app must not track at all; any SDK that declares tracking is blocked (R-01). Not in the Kids category. DPIA before launch. **AdMob SDK not yet approved.** |
| 9a | Age rating **13+ (user decision 2026-12-19)** | ok-with-conditions | Leaderboards/challenges = "Contests: Frequent". Leaderboards, challenges and races sit behind one build-time feature switch so a 9+ build stays possible (§4a). Children's Code still applies in full. |
| 9b | Daily reward wheel | resolved | Replaced by the fixed 7-day calendar (user decision 2026-12-19). Rule 18 keeps it that way. |
| 10 | Name and mode names vs "Lose Them" | ok-with-conditions | See art and content rule 20. |
| 11 | Red-light, bus-lane and box-junction camera data (GDD Q5, T-006) | ok-with-conditions | **No usable official camera-location dataset.** TfL open-data layers for box junctions, bus lanes and traffic signals (real road features) may be used with TfL attribution in a separate non-OSM layer; red-light, bus-lane and box-junction **camera** positions are placed as game design at those real features. FOI lists and council web pages: not usable without a re-use licence. Rules 4, 5, 8. |
| 12 | Police-escape mode name (T-006, updated T-008) | ok | Mode is **Shake the Tail** (user, 2026-12-19). "Out of Sight": **avoid** as a name (2025 game + trade mark filing); fine as plain gameplay text. |
| 13 | Game working title **"Slip Away"** (T-008) | **internal only** | The 2016 game has left the store, but **"SlipAway: Sneak Out Puzzle"** (live game, Oct 2026, escape theme) now uses the name. Medium-high risk for public use (Apple 2.3.7/4.1/5.2.1, passing off). No external TestFlight, store listing or marketing until the clearance in T-008 §B passes and the user approves; I recommend a different public name. R-16. |
| 14 | Growth plan (T-008) | ok-with-conditions | Daily/weekly goals are not contests on my reading; 13+ answer stays Frequent. Weekly board rewards by personal threshold, never rank. Rename "Charlie's Champion", "Houdini on Wheels", launch event "Charlie Brown's Challenge"; board IDs `lb.sa.*` to `lb.st.*`. Rules 23-25. |
| 15 | TfL open data with a registered key (T-008) | ok-with-conditions | Bundling derived layers allowed with attribution (rule 5); no caching clause. Licence ends if TfL stops providing the data or on breach, so TfL layers stay removable. Key never in git, bundle, logs or saved URLs; the app never calls TfL. R-13. |
| 16 | Architecture, starter project, map pipeline (T-003) | ok-with-conditions | Audit must fail closed (missing list, unreadable/binary files); real-name list kept out of the public repo; brand text in road `destination` tags replaced; restored saves (new Keychain key) load without repairs; age-consent service fails closed. Details: T-003 report M1-M5. |
| 17 | Achievement and event names (T-012) | ok-with-conditions | "Clean Getaway", "Vanishing Act", "North Circular Gold" cleared. `ev_a12_showdown` card: no "Race the A12" (rule 21). |

## 2. Art and content rules (art-audio and game-designer follow these before making any art)

**Sources and licences**
1. Allowed asset licences: CC0, public domain, CC BY 4.0/3.0, OGL v3.0, ODbL (map data only), and our own original work. **Not allowed in the shipped game:** CC BY-SA, CC BY-NC, CC BY-ND, "free for personal use", "editorial use only", unknown licence, and anything paid (budget £0). AI-generated assets: record the tool, model version and its terms (commercial use must be allowed) in `docs/CREDITS.md`.
2. Every asset gets a row in `docs/CREDITS.md` **before** it is committed: source URL, author, licence, commercial use yes/no, attribution text. Reference-only images are recorded as "reference only".
3. Never use Google Maps, Street View, Google Earth or Apple Maps imagery or 3D data, not even as reference. Mapillary and Wikimedia Commons are reference only unless the specific file is CC0, PD or CC BY.
4. Map data comes from OpenStreetMap through the scripted pipeline. Manual fixes go in separate patch files. Do not mix non-OSM data into the same feature type (roads, lanes, cameras) as OSM data.
   - **Exception (T-006):** these TfL open-data layers may be used, each kept in its **own** layer and file (never merged into OSM features), with the source, layer URL and extract date recorded in `docs/CREDITS.md`: TfL Yellow box junctions, TfL Bus Lanes, TfL Traffic Signals (TfL ArcGIS open-data hub). Use them only for road features, never as "camera locations". Ordnance Survey-derived geometry from TfL stays in the TfL layer.
   - Not allowed: TfL/police FOI disclosure files, council web pages listing camera sites, the London Datastore "Safety Camera Data for London" set (now access-restricted), and any commercial camera database. Their use needs a written re-use licence first (ask the user before sending any request).
5. Credits text, shown on splash (at least 5 s or until dismissed) and in Settings > About > Data licences:
   `Map data © OpenStreetMap contributors (ODbL), openstreetmap.org/copyright`
   `Traffic sign images © Crown copyright. Contains public sector information licensed under the Open Government Licence v3.0.`
   plus every CC BY credit, and **if any TfL layer is used** (TfL Transport Data Service licence, exact wording):
   `Powered by TfL Open Data`
   `Contains OS data © Crown copyright and database rights 2016 and Geomni UK Map data © and database rights [2019]`
   `Contains public sector information licensed under the Open Government Licence.`
   Camera note in About: `Camera positions are illustrative and may not match real enforcement cameras.`

**Roads, signs and cameras**

6. Road signs come from the gov.uk traffic sign images or TSRGD diagrams. Reproduce them accurately: real shapes, colours, symbols and legal values only. No joke or invented signs in official style. A sign in the game means the same as the real one at that place.
7. No crests, logos, the Royal Arms, crown devices, the TfL roundel or the Johnston typeface anywhere (not covered by OGL). Bus stops, Red Route signs and street furniture use blank or fictional branding.
8. Fixed and average-speed cameras are placed from OSM data (`highway=speed_camera`, `enforcement` relations; re-confirmed T-006). Red-light, bus-lane and box-junction cameras are **placed as game design** at real signal stop lines, bus lanes and yellow boxes taken from OSM or the TfL layers in rule 4 (a real yellow box or bus lane does not mean a real camera is there). Mobile vans are random per run. The game never uses device location, never presents itself as a real camera guide, and never suggests TfL or the police endorse it (TfL licence non-endorsement term). Level data marks each camera `source: osm | design`.

**Buildings, shops, brands**

9. Buildings, landmarks and sculptures in public may be modelled (CDPA s.62). **2D works may not**: no murals, graffiti, posters, billboards, real ads, shop logos or signwriting copied from photos.
10. **Shops are all spin-offs (user decision 2026-12-19).** Every shop on a route, chain or independent (including pubs, cafés, takeaways, petrol stations, car dealers, retail parks), keeps its real building, shopfront layout, shop type and colour feel, so a local recognises the spot. It gets an **original name and logo** that are not confusingly similar to the real ones. Recognition comes from place, building and colours, never from the name or logo. **No real shop name, logo, slogan or mascot appears anywhere in the shipped app**, so no owner permission is needed. Motorway sections (M11) have none. Billboards show fictional in-game brands only.
11. **Colour feel, not brand colours.** Because the colour feel is kept, the logo shape **and** the typeface must both be original, and the real colour + logo-shape combination never appears together. Use the same colour family but not the brand's exact colours (visibly shifted hue, shade or proportions). A famous big-box store on a route becomes a big box in the same colour *family* with a different layout, logo and name (route-specific notes are in the git-ignored `secrets/security-shop-notes.md`). High-enforcement categories (supermarkets, petrol, fast food, coffee, big-box retail) get my closest check.
11a. **Per-shop spin-off checklist** (game-designer lists shops in `data/levels/`; art-audio designs; security-compliance checks each one and records pass/fail; the user approves the list before build, brief §12):
   1. Real shop recorded in an **internal-only** list (not in the app bundle): name on fascia, category, chain or independent, address, OSM id.
   2. Spin-off name is original: not the same word, a near-spelling, sound-alike, rhyme, translation, anagram, abbreviation, initials or pun of the real name, and does not reuse its distinctive word (generic words like "Café", "Motors", "Express" are fine).
   3. Spin-off name is not a real business or mark: web search plus UK IPO search (classes 35 retail, 43 food/drink, 29/30 food, 4 fuel, 36 banking as relevant), and Companies House for the same trade in London. A hit means change the name.
   4. No person's name from the real shop (e.g. "Ali's", "Mario's" becomes a different made-up name), and no real person's name at all.
   5. Logo is our own drawing: different shape from the real logo, no real emblem, mascot, symbol or icon, not traced from a photo.
   6. Typeface is ours (OFL or original, logged in CREDITS), not the brand's font or a lookalike.
   7. Colours: same family allowed, exact brand colours not; never real colour + real logo shape together (rule 11).
   8. No real slogans, product names, menu boards, packaging, uniforms, posters or window graphics.
   9. Building: 3D shape and layout may match (CDPA s.62); any 2D artwork (murals, signwriting, posters) is new, not copied from photos.
   10. Tone: friendly and neutral. No damage, raids, jokes or mocking text aimed at the shop; crash contact plays the generic bump. Name and logo suitable for 9+.
   11. The same chain gets the same spin-off on every route (one record per chain).
   12. Marketing: spin-offs may appear in screenshots only after approval; the real brand name never appears in the store listing, keywords or ads.
   13. Takedown: if a business objects, change its spin-off as a data-only update (the pipeline must allow it).
11b. **Strip real names from map data.** The OSM pipeline must drop `name`, `brand`, `brand:*`, `operator`, `website`, `phone` and similar tags from shop/amenity features before anything goes into the app bundle. Real names may stay only in internal docs. QA check: search the built app bundle for the internal list of real shop names; zero hits.

**Vehicles and police**

12. Cars: fictional maker, model and badge. Features mixed from at least 3 real models from at least 2 makers. None of the grille, light, silhouette or mascot signatures on the avoid list (report §5). Pass the silhouette test. Number plates use a fictional format that cannot be a real UK registration (e.g. our own font and layout, no DVLA age identifier pattern, no "GB"/UKNI strip), and no real personalised plates.
13. Custom number plates: bad-word filter (UK English, plus leetspeak and spacing tricks) and a length cap. **In v1, plate text never leaves the device and is never shown to other players** (Game Center ghosts, leaderboards and multiplayer included). Sharing it later is user-generated content and a significant change (§5).
14. Specials: generic London-style cab (no LEVC TX front, no LEVC/TX/Fairway badges). Generic red double-decker (no roundel, no "Transport for London"/"London Buses", no "Routemaster" name, no New Routemaster glazing). No real operator, courier or utility liveries (Royal Mail, Amazon, DPD, Evri, DHL, Arriva, Go-Ahead, etc.).
15. Police: our own force name (not Met, MPS, Scotland Yard, City of London Police, "London Police", or any real force). Our own crest with no crown and no Brunswick star. Our own chequer layout. POLICE in our own font. Blue lights and two-tone sirens recorded or sourced CC0/CC BY. Never a copy of the Met's car layout. User approves using the report §6 checklist.
16. Tone: no weapons, no blood, no injuries, no arrests, handcuffs or force on screen. No ramming or "takedown" scoring against police. Crashes stay cartoon bumps and spins. Keep collisions "infrequent and mild" for the age rating.

**Audio and fonts**

17. Sounds and music: original, CC0 or CC BY only. No samples ripped from games, TV, films, YouTube or real car videos. Fonts: OFL or another licence that allows embedding in a commercial app, recorded in CREDITS. The Transport typeface needs a licence check before use (R-08).

**Game design and copy**

18. No random rewards of any kind, paid or free: no wheels, spins, mystery boxes or random car drops. Rewards are fixed and shown in advance. No spend nudges (timers, "last chance", shop pop-ups after failing, "ask a parent to buy").
19. Shop prices show the real-money price at the point of purchase. Coin packs are sized so the cheapest useful item does not force a large leftover.
20. Names (updated T-008): the police-escape mode is **"Shake the Tail"**. **"Slip Away" is the internal working title only**: no external TestFlight, store listing, In-App Event, screenshot text, website or social post uses it until the clearance in `docs/reports/T-008-security-compliance.md` §B passes and the user approves. Never use another app's name in keywords. Do not use "Out of Sight" as a name; "get out of sight" is fine as gameplay text. Names: no "Lose Them" or variants ("Lose 'Em", "Lost Them", "Loose Them", any leading "Lose + pronoun"). Not their mode names (Survival, Tournament, Duo, Daily Wheel, Rico's, Heist), their level titles (Limehouse Tunnel, Park Royal Heist, Chigwell as a level title), or their currencies (Tokens, Cash). No Need for Speed, Most Wanted, Burnout, Takedown, Forza, Horizon, Asphalt, Hot Wheels, Traffic Racer marks. Never mention Lose Them, AK Development Studios or Roblox in the app or store listing.
21. Copy and challenges stay in-game only. Never encourage real-world speeding, evasion or "try it on the real road" (Apple 1.4.4, 1.4.5). Include the loading tip "In real life, always drive within the limit."
22. Store icon, screenshots and previews must suit a 4+ audience (Apple 2.3.8) and show only our fictional cars, police and brands.
23. **Permanent IDs stay neutral (T-008).** Bundle ID, leaderboard, achievement, IAP product and Game Center activity IDs never contain the game title or a mode name that could change (they cannot be renamed in App Store Connect). Real place names: always in full ("Charlie Brown's Roundabout"), never shortened to "Charlie Brown's"/"Charlie's", never in the app name, subtitle, keywords or icon, never with Peanuts-style art.
24. **Notifications, event cards and banners (T-008, ICO standard 13, DMCC Act Sch. 20).** Local only, opt-in, at most 1 a week, none 21:00-08:00 local, per-type toggles in Settings, calendar reminder off by default, pre-prompt with equal-weight "Not now". Banned wording: streak/loss ("don't lose"), "hurry", "last chance", "only X left", ticking countdowns (write "Ends Monday"), guilt ("we miss you"), friend comparison, any shop, coin-pack or ad mention. Event rewards: fixed, free, earned by the player's own threshold, **never by rank**; threshold and end date (player's local time) on the card; any rewarded-ad doubling stated on the card; event paints return later in normal play.
25. **Multiplayer with party codes (Drive Together, T-008).** Before it ships: Online Safety Act scope check (ask a lawyer) and my review. Build in: respect `isMultiplayerGamingRestricted` (hide the feature) and `isPersonalizedCommunicationRestricted` (no aliases); aliases shown for Game Center friends only, others "Driver 2/3/4"; no free text, voice or visible plates/liveries; system codes that expire with the lobby; max 4; host can remove; one-tap leave; no rewards or prompts for inviting; only inputs and positions sent; report via Apple.

## 3. Data collected (v1 plan, to be confirmed against the built app)

| Data | Where | Purpose | Linked to user | Tracking |
|---|---|---|---|---|
| Save file (progress, Coins, cars, settings) | On device only | App functionality | No (never leaves the device) | No |
| On-device play counters | On device only; exported only by the player | Product improvement | No | No |
| Game Center (player ID, alias, scores, achievements) | Apple | Leaderboards, achievements | Apple-managed | No |
| StoreKit transactions | Apple | Purchases | Apple-managed | No |
| AdMob (pending approval: R-01): coarse location (IP), device ID, product interaction, advertising data, crash/performance | Google | Third-party advertising (non-personalised, child treatment) | To confirm from SDK manifest | **Must be "No"**: no ATT prompt (user decision), so a tracking SDK cannot ship |
| Declared Age Range band | On device only | Meet state-law duties; no behaviour change in v1 | No | No |

- `PrivacyInfo.xcprivacy` (app): no tracking, no tracking domains. Required-reason APIs (e.g. UserDefaults `CA92.1`, file timestamps `C617.1`) to be declared by platform-ui-engineer at T-003 and reviewed by me.
- No third-party analytics SDK in v1.
- A privacy policy URL is required (Apple 5.1.1(i)), with a plain-English in-app privacy summary readable by a 9-year-old. Hosting needs the user's go-ahead.
- DPIA (ICO Children's Code standard 2) to be written by security-compliance before any ads or Game Center code ships.

## 4. Age assurance and age-law tracker (re-check at every release audit)

Status on 2026-12-19:
- **Texas SB 2420: in force** for new Texas accounts since 2026-06-04 (Fifth Circuit stay; Supreme Court declined to vacate, 2026-07-06; merits decision pending).
- Utah: 2027-05-06. Louisiana: 2027-07-01. California AB 1043 and Alabama: 2027-01-01.
- Brazil ECA Digital: in force 2026-03-17 (loot boxes banned for minors).
- Australia, Brazil, Singapore adult gating: 18+ apps only.
- TfL Transport Data Service licence: re-read at each release audit (TfL may revise it without notice; last read 2026-11-28 archive, T-008).

Spec for the architect:
- Use the Declared Age Range API where eligible (iOS 26.2+ SDK), read-only. Child treatment stays on for everyone regardless of the band.
- Read StoreKit `ageRatingCode`, and use PermissionKit's Significant Change flow when a significant change ships.
- Decide how to receive consent-revocation notifications without our own server (R-05).
- The minimum iOS version must allow this, or the architect states the fallback.

## 4a. Age rating 13+ and the 9+ switch (user decision 2026-12-19)

- Ship at 13+: questionnaire answers "Contests: Frequent" (leaderboards, weekly board, Game Center challenges, Competition events), cartoon violence "Infrequent/Mild", Advertising yes, Loot boxes no, Gambling no, Simulated gambling none, Messaging/chat none, UGC none (plates stay on device, rule 13).
- **Feature switch:** one compile-time/bundled-config flag (no remote config, no server) turns leaderboards, challenges and races off or makes them opt-in. Owner: technical-architect specs it; QA tests both states. With it off, re-answer Contests ("None" or "Infrequent") before submitting a 9+ build.
- **In-game daily/weekly goals (T-008):** on my reading not "contests" (Apple's definition needs users to "compete with one another"). The 9+ build may answer **Contests: None** only if: no rank, comparison, share or friend ghost on goals, medals or bests; UI says "Goals" not "Challenges"; no "Competition" In-App Events or "board" copy; rewards fixed. If any slips, answer Frequent (13+). Apple has not confirmed this reading.
- A later 13+ to 9+ move is an age-rating change: significant change item 1 below.
- 13+ does not relax anything: Children's Code, child ad treatment, no tracking, no random rewards and the no-nudge rules stay for everyone.

## 5. Significant changes register (must be reported to Apple / trigger parental consent where required)

Any of these after launch is a significant change. It needs a security-compliance review, an updated age-rating questionnaire and the PermissionKit significant-change flow:
1. Any age-rating change (e.g. 13+ to 9+ by turning the contests switch off, or any move up).
2. Adding chat, messaging, voice or real-time multiplayer with strangers (Drive Together).
3. Sharing user-generated content (custom plates, names, liveries) with other players.
4. Turning on personalised ads, tracking or ATT, or adding any analytics or ad SDK.
5. Adding random rewards, loot boxes or wheels, or anything that could be "simulated gambling".
6. Adding accounts, our own server, or collecting any new data type.
7. Adding real-world location use.

## 6. Security baseline (applies from T-003)

- Purchases: grant only inside StoreKit 2 `.verified`. "Remove ads" from `Transaction.currentEntitlements`. On a refund (`revocationDate`), remove the refunded Coins down to a floor of 0 and never remove an owned car.
- Saves: Codable file with a checksum/HMAC and range checks on load. Coins change only through `GameCore` rules. A tampered save resets the affected values, not the whole save, and does not punish.
- Leaderboards: rule-based plausibility in `GameCore` before submission (minimum physical route time, replay/input sanity). App Attest needs a server, so it is out of scope in v1 (R-06). **Leaderboards never submit values read from the save (T-034):** a score is submitted only from the result of a run that just finished in this session and passed the plausibility check. Saved "best" times, coins or stats are for display only; never re-submit or back-fill them (a tampered save must not reach Game Center).
- Secrets: none in the repo or bundle. `git log` scanned 2026-12-19 (T-008 re-scan): clean. AdMob IDs go in a non-committed xcconfig. **TfL app key:** used only by the offline map pipeline, never by the app; kept in a git-ignored `.env.tfl` (covered by `.env*`) or the macOS Keychain; read from the environment; never echoed or logged; `app_key=` stripped from any saved URL, cached response or log under `data/` or `docs/`.
- **Internal real-name lists (T-003):** the repo is public. The banned real shop/brand name list and any real-to-spin-off mapping live in the git-ignored `secrets/` folder, never in `docs/` or anywhere committed. The `audit` command exits non-zero if the list is missing or empty or a file cannot be read.
- Age signals are held in memory only (never saved, logged or sent). Consent checks fail closed: if PermissionKit is unavailable or signals are unknown, significant-change features stay off.
- **TestFlight script (T-055):** `check` and `archive` read App Store Connect with the API key (GET only); only `upload` sends a build, and only for the named commit. The API key is not approved for signing (D-P17). Each build needs my approval of its commit.
- Third-party code: every SDK needs a reason, its privacy manifest and my approval. Only AdMob is proposed so far (not yet approved).
- No ATT (user decision): no `NSUserTrackingUsageDescription` in Info.plist, no `ATTrackingManager` call, no IDFA access. Note: iOS blocks requests to any `NSPrivacyTrackingDomains` an SDK declares when ATT was not granted, so a tracking-declaring SDK may also fail at runtime.

## 7. Open risks

| ID | Risk | Owner | Action |
|---|---|---|---|
| R-01 | AdMob's bundled privacy manifest may declare Device ID "used for tracking" or list tracking domains. With **no ATT prompt (user decision)** that is a hard stop, not a label tweak. | security-compliance + monetization-strategist | Before approval: inspect the exact SDK version's `PrivacyInfo.xcprivacy` (`NSPrivacyTracking`, `NSPrivacyTrackingDomains`, collected types marked tracking) and the Xcode privacy report of an archive. If tracking = true or any tracking domain is listed: do not ship AdMob; choose a network whose manifest declares no tracking, or ship v1 with no ads (IAP only). Asking ATT goes back to the user. |
| R-02 | Contests make the game 13+. | resolved (user, 2026-12-19) | 13+ accepted. Contests switch keeps a 9+ build possible (§4a). |
| R-03 | UK PECR / EU ePrivacy consent for ad SDK device storage when every player is treated as a child (no consent prompt). | user | **Ask a lawyer** before UK/EU launch with ads. Fallback: ads-off build for UK/EEA. |
| R-04 | US COPPA mixed-audience: whether a neutral age screen is required even with child treatment for all. | user | **Ask a lawyer** before US launch. |
| R-05 | Texas consent-revocation server notifications need a server we don't have. | technical-architect, user | Accepted with conditions (T-003): no account or server data, so nothing to act on server-side; Apple blocks launch on revocation; app re-queries signals at launch and foreground. Configure the notification URL when any server or account is added. **Ask a lawyer** before US launch that this meets SB 2420 developer duties. |
| R-06 | Fake leaderboard scores from jailbroken devices (no server, no App Attest). | gameplay-engineer | Accept for v1 with client-side plausibility checks; revisit if multiplayer adds a server. |
| R-07 | Car, police, shop and brand lookalikes drifting too close during art iteration (EU virtual-design rights, passing off, UK TMA s.10(3) "unfair advantage" of famous get-up). Keeping the colour feel of famous chains in their real locations is the closest point. | art-audio, user | Per-shop checklist (rule 11a), my review and user approval before build-out. **Ask a lawyer** for a short look at the five most famous chain spin-offs before launch if budget allows; otherwise shift their colours further. |
| R-08 | Transport typeface (direction signs): licence of available digital versions unclear. | art-audio | Find a version with a commercial embedding licence at £0, or use gov.uk sign images that already contain lettering. Report before making direction signs. |
| R-09 | Real shop names. | closed (user decision 2026-12-19) | All shops are spin-offs; no real names in the app (rules 10-11b). Remaining risk sits in R-07. |
| R-10 | Age-law landscape changing fast (Texas merits ruling, 2027 state dates, Brazil enforcement). | security-compliance | Re-check at every release audit; update §4. |
| R-11 | Apple's reading of a police-evasion game under 1.4.4 / Section 5 ("encourage criminal or clearly reckless behavior"). | growth-liveops | Fictional framing, no real-world encouragement in metadata, Clean Licence mode highlighted in review notes. |
| R-12 | ODbL request handling: we must be able to provide extract + pipeline + patches on request. | technical-architect | Keep the pipeline reproducible. Add a contact route to the credits screen (needs the user's go-ahead for any public hosting). |
| R-13 | TfL open-data licence: amended OGL v2, applies from registration and lasts only while TfL provides the data and we comply; no rights after it ends; TfL may revise it without notice. | technical-architect, security-compliance | User decided to register (2026-12-19). Keep each TfL layer in its own removable file; prefer hub layers under plain OGL (Bus Lanes, Traffic Signals); record licence per layer in CREDITS; re-read the licence each release audit. |
| R-14 | Camera placement looks "real" (e.g. red-light camera at a real junction) and players treat it as a real-world guide, or a real camera is absent. | game-designer, growth-liveops | "Illustrative" note in About; never market real camera knowledge; Apple 1.4.4. |
| R-15 | Mode-name and title clearance not checked on UK IPO/EUIPO/USPTO directly (search pages need a human). | user | Run the manual steps in T-008 §B for "Slip Away" (or the chosen public name) and "Shake the Tail"; record in `docs/store/name-check.md`. |
| R-16 | Working title "Slip Away" collides with the live game "SlipAway: Sneak Out Puzzle" (Oct 2026) and the utility "SlipAway: Escape Call & Safety". | user, growth-liveops | Internal only (rule 20). Clear before external TestFlight or listing; I recommend another public name. **Ask a lawyer** if the user wants to keep it publicly. |
| R-17 | Drive Together (party codes, strangers) may bring the game into the UK Online Safety Act (Ofcom: matchmaking with strangers is a user-to-user feature). | user, technical-architect | **Ask a lawyer** on scope before it ships; if in scope, illegal-content, children's access and children's risk assessments. Safeguards in rule 25. Significant change item 2. |
| R-18 | Names touching others' marks: CHARLIE BROWN (Peanuts, games), HOUDINI (US class 9). | growth-liveops | Rename "Charlie's Champion", "Houdini on Wheels" and the "Charlie Brown's Challenge" event; rule 23. |
| R-19 | Public GitHub repo exposes internal compliance material (real shop list, spin-off mapping). | technical-architect, user | Keep such files in git-ignored `secrets/` (§6); consider making the repo private before art build-out. 2026-12-19: route-specific brand notes moved to `secrets/security-shop-notes.md`; older commits still contain them (history rewrite or private repo is a user decision). |
