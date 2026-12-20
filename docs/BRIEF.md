# Game brief: London driving game (working title: Slip Away)
owner: producer (the user's brief, v2, 2026-12-19). Source of truth for Concept. Producer decisions that fill gaps are in "Producer decisions" at the end.

## 1. Pitch

A friendly, non-violent driving game set on real London roads. You weave through real traffic on recognisable routes like the A406 North Circular, rack up points for near misses and clean driving, shake off the police, and set times your friends have to beat. It looks bright and chunky so it runs well on a phone, but the places are true to life: the right roads, junctions, signs, markings and cameras.

3D iPhone game; iPad too if it costs little.

**Inspiration:** the Roblox game *Lose Them* by AK Development Studios (https://www.roblox.com/games/82419586468809/Lose-Them), a London police-chase driving game with levels on the M11, A406 and A12, a survival mode with daily rewards, a tournament mode with equal car tuning, and leaderboards. We are making an original game in the same genre. **Do not copy its name, levels, art, cars, UI or code.** Unlike Lose Them, our game has **no weapons of any kind**.

Other references for scoring and feel: *Traffic Racer* (near-miss and high-speed bonuses), *Need for Speed: Most Wanted* (heat levels and escapes), *Forza Horizon* (skill chains), *Burnout* (near misses).

## 2. Look and feel

- **Visual references:** *Hot Wheels Unleashed*, *Lose Them* (Roblox) and *Asphalt*. Real-world proportions for roads, junctions and buildings; chunky, glossy, bright cars; punchy speed effects (motion blur, speed lines, boost flashes) like Asphalt; soft baked lighting and simple materials so it runs on a phone. Readable at a glance on a 6-inch screen.
- **Realism rule:** if it's a specific real place, it must be recognisable. Road layout, lane count, junction shape, road markings, signs and speed limits must match the real road. Building shapes, colours and shopfronts close enough that a local knows where they are. (Shop names and logos: see §8.)
- **Tone:** fun, friendly, no blood, no injuries, no weapons, no swearing. Crashes are bouncy and cartoon-safe: cars spin, bump and shake, nobody gets hurt. Police "catch" you, they don't attack you.
- **Performance target:** 60 fps on iPhone 13 and newer, 120 fps where ProMotion allows; the architect sets the minimum iOS version and device. A 15-minute session must not make the phone hot.

## 3. The map

Routes for v1, each about 2 to 3 minutes to drive:

| # | Route | Notes |
|---|---|---|
| 1 | **A406 North Circular: Charlie Brown's Roundabout to Enfield** (westbound via Walthamstow and Edmonton) | **Vertical slice route.** Charlie Brown's is in South Woodford, where the A406 meets Southend Road (A1400) and Chigwell Road (A113) under the M11 link flyovers. |
| 2 | **A12: Redbridge Roundabout to the Mile End exit** | |
| 3 | **A13 around Beckton** | |
| 4 | **M11: Loughton (J5) to the next exit** | **Southbound towards J4** (confirmed by the user 2026-12-19). If J5 has no southbound on-slip, the run starts on the carriageway just south of J5. |

- **Length vs 2 to 3 minutes:** routes 1 and 2 take longer than 3 minutes at real limits. The designer decides: split each road into 2 to 3 minute **sections** that also chain into a full run, and/or scale the map slightly. Report the choice.
- **Side roads** drivable for a short way (default 200 m), then blocked naturally (roadworks, closed road).
- **Cameras, all of them, all working:** fixed speed cameras (flash + ticket if over the limit), average-speed zones if the route has them, red-light cameras, bus-lane cameras and box-junction cameras, at their real positions.
- **Data sources:** road geometry, lanes, signals and camera positions from **OpenStreetMap** (ODbL: credit in the app and in `docs/CREDITS.md`). UK road signs are Crown copyright, reproducible under the Open Government Licence if reproduced accurately with a Crown copyright statement (https://www.gov.uk/traffic-sign-images). **No Google Maps or Street View imagery or 3D data.** The user supplies no photos; art-audio works from OpenStreetMap plus openly licensed photos (e.g. Mapillary, Wikimedia Commons, credited).
- **Map system:** adding a new road must be data, not code.

## 4. Game modes

| Mode | What you do | Slice | v1 | Later |
|---|---|---|---|---|
| **Time Trial** | Drive a route as fast as you can. Crashes and tickets add time penalties. Ghost of your best run. | ✓ | ✓ | |
| **Lose Them (Police Escape)** (rename: must not use "Lose Them" in the shipped game) | Police chase you. Survive and get out of sight to escape. Longer = higher heat and score. Caught if police box you in and you stay stopped for 3 s. | | ✓ | |
| **Clean Licence** | One offence ends the run instantly: speeding past any camera, running a red, entering a bus lane, blocking a box junction, or being seen speeding by police. Surprises: **mobile speed camera vans** in different places each run, **unmarked police cars** that look like traffic, temporary roadworks limits. Score = distance and time completed, medals for finishing clean. | | ✓ | |
| **Free Roam** | Drive anywhere on unlocked routes, no timer. | | ✓ | |
| **Drive Together / Races** | Race friends or cruise together via Game Center. | | | ✓ (design now, build later) |

## 5. Scoring, coins and progression

Earn points and coins (all values in `data/tuning/`, designer picks starting numbers):
- **Near miss:** closer and faster = more. Chains multiply.
- **Clean section:** a stretch with no contact.
- **Speed bonus** in Time Trial and Police Escape.
- **Escape bonus:** breaking line of sight, escaping a heat level.
- **Clean Licence bonus:** every camera passed legally, every red respected; spotting an unmarked car or mobile van before it catches you.
- **Daily and weekly challenges** (e.g. "10 near misses on the A406").
- **Medals:** bronze, silver, gold per route and mode.

**Penalties:** crashes cost time and break chains; camera flashes give tickets (coin fine in Time Trial and Police Escape; instant end in Clean Licence). No penalty ever takes away an owned car.

**Progression:** start with **2 to 3 basic starter cars**. Coins and XP unlock better cars, upgrades (engine, handling, brakes, tyres) and cosmetics (paint, wheels, custom number plates with a bad-word filter). Routes unlock by playing. Whole game completable at zero spend.

## 6. Cars

- Classes: small hatchbacks, saloons, estates, hot hatches, SUVs, vans, sports cars, plus a London-style black cab and bus as fun specials.
- **Fictional cars inspired by real ones.** No real makes, models, badges or names; no copying distinctive design features (grilles, badges). security-compliance checks every car design.
- Traffic matches London: lots of hatchbacks, vans, buses, cabs and delivery vans, realistic density.

## 7. Police

- Non-violent: chase, box in, roadblocks at higher heat. No guns, no ramming off the road, no arrests on screen; "caught" is a cheerful end screen.
- Heat 1 to 5 sets count and behaviour. Unmarked cars in Clean Licence and at higher heat.
- **Fictional London police force inspired by the Met:** UK look (blue and yellow chequered livery, light bars, sirens) but own name, crest and logo. Never the Metropolitan Police's name, crest, logo or exact livery (https://www.met.police.uk/advice/advice-and-information/f/af/filming/using-ip/met/using-met-intellectual-property/).

## 8. Real shops and brands

- **Big chains and franchises:** fictional lookalikes. Same building and shop type, similar colour feel, original name and logo not confusingly close to the real one.
- **Small independent shops:** real names and shopfronts, after security-compliance checks each one (registered trade marks), lists them in `docs/CREDITS.md`, and removes any that objects.
- Road names, place names, landmarks (as buildings) and street layouts used as they are.

## 9. Monetisation (monetization-strategist researches and refines)

- **Rewarded ads (~30 s):** double coins after a run, free continue, daily reward wheel. Always optional.
- **Interstitials:** only between runs, frequency-capped. Never while driving.
- **Banners:** menu and garage only.
- **Coin packs**, a one-off **Remove ads**, possibly a starter pack.
- **No loot boxes or paid random rewards.** Every purchase shows exactly what you get.
- **Players may be young.** UK Children's Code: high privacy by default, no personalised ads for under-18s, no nudges to spend (https://ico.org.uk/for-organisations/childrens-code-hub/top-tips-for-games-designers-how-to-comply-with-the-children-s-code). Include App Tracking Transparency.
- **Target age rating: 9+.**

## 10. Multiplayer (later, plan now)

Game Center friends, invites and races (no own servers in v1). Leaderboards per route and mode, achievements and challenges from v1. Car physics and race state deterministic enough to add real-time multiplayer later without a rewrite.

## 11. Name

growth-liveops proposes 5 names with App Store availability checks and no trade mark clashes (nothing close to "Lose Them"); the user picks.

## 12. What the user approves

`docs/GDD.md`, `docs/MONETIZATION.md`, `docs/GROWTH.md`, `docs/ARCHITECTURE.md`, the police force design, the car designs, and the list of real shop names before they're built. A screenshot of Charlie Brown's Roundabout before building the rest of route 1.

## 13. First steps

1. game-designer: GDD from this brief.
2. monetization-strategist and growth-liveops: their plans, alongside.
3. security-compliance: early review of §3, §6, §7, §8, §9 before any art is made.
4. technical-architect: architecture with a data-driven map pipeline (OpenStreetMap to RealityKit), traffic AI, police AI and camera system as separate, testable parts.
5. Vertical slice: first section of route 1 from Charlie Brown's Roundabout, one starter car, Time Trial, traffic and working speed cameras.

## Producer decisions (gaps the brief left open; the user can overrule at the checkpoint)

- **Devices:** universal iPhone + iPad build, landscape (iPad also allows portrait, an App Store rule, D-A21). iPhone is the target; iPad gets the same game scaled, no iPad-only work.
- **Driving rules:** UK left-hand traffic, right-hand-drive cars, mph everywhere, UK English spelling.
- **Controls:** the designer proposes; default on-screen touch (steer + accelerate/brake) with tilt as an option.
- **Offline:** every single-player mode works fully offline. Game Center and ads are optional extras.
- **Conditions:** daytime, dry weather only in v1.
- **Accessibility:** v1 includes reduce motion (turns off blur and speed lines), colour-blind-safe HUD and camera warnings, adjustable control size, haptics toggle.
- **Budget (confirmed by the user 2026-12-19):** £0 for assets, tools and services. CC0 / CC-BY / OGL / ODbL sources and original art only; no paid SDKs, fonts, models, sounds or hosting.
- **Apple Developer Program:** the user has an account (confirmed 2026-12-19). Game Center and StoreKit sandbox testing are available; signing details are set up with the user at T-003, never committed.
- **Police Escape mode name:** the shipped mode may not be called "Lose Them"; the designer proposes a name.
- **Analytics:** no third-party analytics SDK in v1 unless monetization-strategist and security-compliance both justify one; App Store Connect analytics plus on-device counters by default.
- **Daily rewards (user decision 2026-12-19):** no reward wheel or any random reward. A fixed 7-day reward calendar replaces the wheel in §9; every reward is shown in advance. Rewarded ads may double a day's reward but never randomise it.
- **Tracking (user decision 2026-12-19):** every player is treated as a child for ads: non-personalised ads only, no IDFA, no age gate, and therefore no App Tracking Transparency prompt (replaces "include ATT" in §9). The app must not track in Apple's sense; if anything ever needs tracking, it comes back to the user.
- **Age rating (user decision 2026-12-19):** target 13+ (replaces 9+ in §9), because leaderboards and challenges count as frequent contests (docs/SECURITY.md R-02). Keep a route back to 9+: leaderboards, challenges and races sit behind one remote-free feature switch so a 9+ build can turn them off or make them opt-in. Children's Code rules still apply in full: players may be under 18.
- **Shops (user decision 2026-12-19, replaces the independent-shop rule in §8):** every shop on a route, chain or independent, is a **spin-off**: same building, shopfront layout, shop type and colour feel, so a local recognises the spot, but an original name and logo that are not confusingly similar to the real ones (no near-spellings or sound-alikes). No real shop names, so no owner permission is needed. Recognition comes from place, building and colours, not from the name. Process: game-designer lists shops per route in data/levels/; art-audio designs each spin-off; security-compliance checks each one against the real name and mark; the user approves the list before it is built (§12). Motorway sections (e.g. M11) have none.
- **GDD open questions (user answers 2026-12-19):** police-escape mode is called **Slip Away** (subject to security-compliance's name check); cameras not in OSM use TfL/open data if the licence allows, otherwise placed at real junctions and bus lanes and marked approximate; route 3 is A13 eastbound Canning Town to the A406 at Beckton; no pedestrians in v1. Sections at 1:1 scale accepted; M11 J5 southbound start confirmed.
- **Working title (user decision 2026-12-19):** **Slip Away**, for now. Needs an App Store search and UK IPO / EUIPO / USPTO trade mark check as an app name (not only as a mode name). Because the game and the police-escape mode would share the name, the mode name is open again (producer default: "Shake the Tail").
- **Names (user decision 2026-12-19):** game working title **Slip Away** (not public; may change before launch; trade mark and App Store clearance due before any public use). Police-escape mode is **Shake the Tail** ("Out of Sight" rejected: 2025 game + trade mark filing).
- **TfL open data (user decision 2026-12-19):** the user registers a free TfL open data account. TfL layers (yellow boxes, bus lanes, signals) may be used in the map pipeline with "Powered by TfL Open Data" + OS/Geomni attribution, each in its own file. Any key stays out of git (Keychain or a git-ignored file); agents never read it. Non-speed cameras are placed by design and called "illustrative" in the About screen.
