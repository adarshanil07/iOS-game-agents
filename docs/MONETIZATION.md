# Monetization plan
owner: monetization-strategist · status: draft v2 (awaiting the user's approval) · date: 2026-12-19
evidence: docs/reports/monetization-research.md · brief: docs/BRIEF.md §5, §9 and "Producer decisions" · decisions: docs/DECISIONS.md D-P03
Aligned with the GDD and `data/tuning/economy.json` (T-010). Where names or numbers differ, the GDD and the JSON win and this file is edited to match.

User decisions applied (2026-12-19): target age rating **13+**, with a build-time feature switch that allows a 9+ build; **no ATT prompt**; every player treated as a child for ads (non-personalised only); fixed 7-day reward calendar (no wheel); working title Slip Away (internal only); police-escape mode is **Shake the Tail**. Prices are unchanged from v1 of this plan. Modes that pay Coins: Time Trial, Shake the Tail, Clean Licence (Free Roam pays no run payout per GDD).

## Model and why

**Free to play, one main model: ads for everyone (rewarded first, light interstitials, menu banners) plus a small shop: 3 coin packs, a one-off Remove Ads, one starter pack.** No subscription, no energy, no random rewards, no second currency.

Why it fits:
- It is what the closest comparables do (Traffic Racer, Hill Climb Racing, Smashy Road: free, ads, a Remove Ads item around USD 2 to 5). Fingersoft says few players pay, so ads are how the rest of the audience is monetised (research §1, §2).
- Sessions are short (2 to 3 minutes per run) with natural gaps between runs, which suits rewarded and between-run ads and never needs an ad during driving.
- Many players may be under 18 (Roblox inspiration). The plan therefore avoids everything the ICO and Apple flag for children: random rewards, time-limited offers, nudges (research §3). The Children's Code applies in full even at 13+.
- Rating 13+ (leaderboards and challenges count as frequent contests, SECURITY R-02). Money side: no loot boxes, no gambling, no simulated gambling, so purchases never raise the rating. A 9+ build (competitive features off, see below) needs no change to products or ads.
- Simple: three coin packs, two other items. Fewer things to build, test, review and explain.

Purchases buy **saved time and convenience** (Coins, no ads). Nothing is sold that wins against other players: ranked runs use equal tuning (GDD, `cars.json` `rankedAllowed`), so Coins, upgrades and the starter-pack car give no leaderboard advantage. Weekly rewards depend only on the player's own result, never on rank (D-P03). In a 9+ build, leaderboards, Game Center challenges and races are off and daily/weekly items are called "Goals"; the shop is unchanged.

### Rejected alternatives
1. **Premium (paid up front, no ads, e.g. GBP 3.99 to 6.99).** Best for trust and the cleanest for children, but a new game with no marketing budget gets very few installs at a price, and friends cannot try it to join leaderboards. Revisit only if the user wants zero ads.
2. **Heavy F2P with random reward packs and energy (Asphalt 9, CSR2 style).** Highest revenue per payer in the genre but conflicts with the brief (no loot boxes), the age-rating plan (Apple lists loot boxes at 9+ and simulated gambling at 13+/18+, so it would also risk the 13+ target) and the Children's Code. Rejected.
Also considered and left out of v1: a VIP subscription (Hill Climb Racing 2 has one). Adds renewal and refund handling and parental-spend risk for little value in a game this size. Revisit after launch data.

## Products

All are StoreKit 2. Product ids use the bundle prefix chosen by the architect (shown as `<bundle>`). Prices are **tier targets**; the exact GBP and USD points are picked in App Store Connect (see Pricing). "Net" is proceeds after VAT and Apple's 15% (Small Business Program), shown for UK only: net = price / 1.2 x 0.85.

| Product id | Type | Price tier (GBP / USD) | Net per sale (UK) | Grants (exactly) | Where offered |
|---|---|---|---|---|---|
| `<bundle>.coins.small` | Consumable | 1.99 / 1.99 | about 1.41 | 15,000 Coins | Shop |
| `<bundle>.coins.medium` | Consumable | 4.99 / 4.99 | about 3.53 | 50,000 Coins | Shop |
| `<bundle>.coins.large` | Consumable | 9.99 / 9.99 | about 7.08 | 120,000 Coins | Shop |
| `<bundle>.removeads` | Non-consumable | 2.99 / 2.99 | about 2.12 | Removes banners and interstitials forever. Rewarded ads stay available as an optional choice. Restorable. | Shop, Settings (with a Restore Purchases button) |
| `<bundle>.starter` | Non-consumable (one per Apple ID) | 3.99 / 3.99 | about 2.83 | 20,000 Coins + the car **The Zing** (`zing`, tier 1 hot hatch; also buyable with 8,000 Coins and level 4; the pack grants it at any level) | Shop only |

Rules for every product:
- The shop card shows the exact contents (number of Coins, which car, which ads go away) and the local price before Apple's payment sheet. No hidden bonus, no "mystery" item, no random element.
- Coins per pound is nearly flat (about 7.5k, 10k, 12k per GBP) so there is no strong push to the biggest pack. No "Best value" or "Most popular" badges, no strike-through prices, no countdown, ever.
- The starter pack is always in the shop until bought. It is never shown as a pop-up, never has a timer, and never says "limited". It is not offered before the player has finished their first run (`notOfferedBeforeFirstRunFinished`). Its card says plainly that the Zing can also be bought with Coins.
- Starter pack restore must not grant the Coins twice: store a "starter claimed" flag in the save keyed to the transaction id (architect and platform-ui-engineer to design; security-compliance to review).
- Max pack is GBP 9.99 / USD 9.99 on purpose: no GBP 49.99 packs (Hill Climb Racing has them) in a game children may play.
- Purchases use Apple's standard sheet only, so Ask to Buy and Screen Time limits work. No custom one-tap purchase buttons, no purchase buttons on the results screen, no purchase prompts mid-game.
- Coins are never spent without a confirm step for any item costing more than 10,000 Coins (accidental taps).
- Owned cars and Remove Ads are never taken away (brief §5).

## Ads

Network and SDK: see "Ad network" below. All ads are **non-personalised for everyone** in v1 (see Children and privacy). Caps below are mirrored in `economy.json` `adCaps`.

| Format | Where | Frequency and caps | Notes |
|---|---|---|---|
| **Rewarded video (about 30 s, always the player's choice)** | (1) Results screen: "Watch an ad to double the Coins from this run". (2) Continue: after a crash-out in Time Trial or Shake the Tail, or the offence that ends a Clean Licence run, "Watch an ad to continue from here". (3) Daily calendar reward: "Watch an ad to double today's reward" (fixed amount doubled, never random). (4) Garage: "Watch an ad for 1,000 Coins" (see Economy). | (1) once per run. (2) once per run, never twice in a run. (4) max 5 per day. Overall max 12 rewarded ads per day. Button is shown only when an ad is loaded; if none is, the button is hidden, not greyed with a hint. | The reward is only granted after the ad completes. Closing early gives no penalty and no scolding message. Reward buttons are plain and labelled "Watch ad". No countdown timers on any ad prompt; results and continue screens wait for the player. |
| **Interstitial** | Only on the transition from the results screen to the next action (menu or another run). | **Grace period:** none during the first 3 completed runs and the first 24 hours after install. Then max 1 per 3 completed runs, at least 3 minutes since the last interstitial, max 6 per day. Skipped if the run lasted under 60 s, if a rewarded ad was watched in the last 3 minutes, and for 24 hours after any Coin pack purchase. | Never shown at launch, on resume from background, while the shop is open, or after a purchase. Never triggered by a button that looks like something else (it appears only after the player taps a normal "Next" or "Menu" button). The ad must be closable by the network's standard close control. |
| **Banner** | Main menu and garage only, anchored to the bottom safe area. | Always visible on those two screens (standard banner, no animation). | Not on the shop or Restore Purchases screens (to avoid mis-taps beside buy buttons), not on results, settings or any in-run screen. Revenue from landscape banners is expected to be small; they are the first thing to drop if the garage feels cramped. |

**Never interrupted, no ad of any kind:** any driving in any mode, the countdown, the first run ever, the tutorial, Free Roam, camera-flash and ticket moments, the shop, settings, parental or privacy screens, and any screen shown right after a purchase. Remove Ads kills interstitials and banners; rewarded ads remain as optional extras because they give something.

**Offline:** with no network, no ad is shown and every ad button is hidden. The game stays fully playable (brief decision: single-player works offline).

### Ad network
**Recommendation: Google AdMob (Google Mobile Ads SDK for iOS), directly, no mediation in v1.** Reasons:
- Supports the age-treatment setting (`ageRestrictedTreatment`, with `.child`) and legacy child-directed flags, which are what we need to run non-personalised ads for everyone (research §3).
- iOS SDK has had privacy manifest support since 11.2.0 (2024-03-14). The current framework must still be checked for the bundled `PrivacyInfo.xcprivacy` (research §3, §4).
- Rewarded, interstitial and banner formats in one SDK; large advertiser base for a UK audience.
- One SDK is easier for security-compliance to review than a mediation layer plus several network adapters, each of which would be more third-party code and more data flows.
Alternative considered: a mediation platform (Unity LevelPlay, AppLovin MAX). More networks usually lift fill and price, but each adds adapters and review work. Not found: any measured revenue difference for this game. Revisit after launch if fill is poor.
Steps that need the user: create an AdMob account and set the app's child/age treatment there. Nothing is installed or sent until the user approves.
**Hard stop (docs/SECURITY.md R-01): the AdMob SDK is not yet approved.** Because there is no ATT prompt, the app must not track at all, so any ad SDK whose privacy manifest or data disclosure declares tracking is blocked. No ad code ships until security-compliance has checked the actual framework's `PrivacyInfo.xcprivacy` and data disclosure and approved it. Also open: legal advice on UK/EU ePrivacy consent (R-03) and US COPPA (R-04) before launch with ads.
**Fallbacks, in order:** (1) another network that passes the same check, still non-personalised, still no tracking; (2) **no ads in v1**: ship free with the shop only. Under fallback 2, Remove Ads (`removeads`) is not shown and the rewarded hooks (double payout, continue, garage Coins, doubled calendar day) are hidden, with the shop and the daily calendar otherwise unchanged. Product ids stay reserved so ads can be added later. The game is complete either way (it is fun with zero spending). Ads-off is also the fallback for UK/EEA if R-03 is not cleared.
Hard requirements for security-compliance to confirm: child treatment on every request, no IDFA used, SDK data disclosure matches our App Privacy answers ("No tracking"), ad content capped to suit 13+ and children in the audience (block gambling, dating, alcohol, politics categories in AdMob), no SDK network calls before the settings are applied.

## Children and privacy

- **Approach: treat every player as a child for ads.** Every ad request uses child treatment (non-personalised, no IDFA, no remarketing). No age question is asked. This is simpler and safer than an age gate (which children can bypass anyway) and satisfies "no personalised ads for under-18s" and "high privacy by default". Cost: lower ad income than personalised ads (size not found in any source).
- **App Tracking Transparency: none (user decision 2026-12-19).** The app does not track, no ATT prompt is shown, the App Privacy label says "no tracking", and `PrivacyInfo.xcprivacy` lists no tracking domains. If anything ever needs tracking, it goes back to the user first.
- **No Kids Category submission.** The game targets 13+ general audience, so we avoid the Kids Category's extra restrictions on third-party ads and analytics. Children's Code rules still apply because players may be under 18. security-compliance has this as ok-with-conditions (SECURITY row 8).
- **No account, no sign-up, no email, no chat.** Game Center only (name and avatar come from Apple). No data sent to our own servers in v1.
- **No spend nudges:** no countdown timers, "limited time", "only today", "last chance", flashing buy buttons, shop pop-ups after losing or crashing, or messages like "buy coins to win". No copy that tells a child directly to buy or to ask a parent to buy (CMA principle). Out-of-Coins states say how much more you need and show earn options first; the shop link sits in the garage only.
- **No fake scarcity or fake timers** (also unfair commercial practice under UK consumer law). The only timers: the real daily reward reset, shown as plain text.
- **Spending visibility:** the shop and every price show the real local price. Apple's own sheet confirms. Parents can use Ask to Buy and Screen Time; the Settings screen links to Apple's guidance.
- **Game Center / challenges:** no paid advantages, no paid entry to anything.
- A privacy summary screen (plain language, readable by a 9-year-old) states: no personalised ads, no tracking, what ads are, how to remove them. Drafted by growth-liveops/platform-ui, reviewed by security-compliance.

## Economy

One currency (**Coins**), earned in play, spent in the garage. **XP** is separate, unbuyable, and unlocks routes and cars (brief §5). No hard currency, no energy, no timers on progression. All numbers below mirror `data/tuning/economy.json` (and `cars.json` for car prices); the JSON is the source for code.

**Sources:**
- Run payouts: 0.1 Coins per score point plus a 200 Coin finish bonus, rounded down; target about 600 Coins per typical 2 to 3 minute run (about 10,000 Coins per hour including menus).
- Medals, first time per route and mode, cumulative: bronze 500, silver 1,000, gold 2,500.
- Daily challenges: 3 a day at 500 Coins each. Weekly challenge: 1 at 5,000. Rewards depend only on the player's own result, never on rank. (9+ build: these are called "Goals".)
- **Daily reward: a 7-day calendar with fixed, visible rewards** (see decision below): 500, 500, 1,000, 1,000, 1,500, 2,000, 3,000 Coins. One claim per UTC day, resets at 00:00 UTC. A missed day pauses the calendar, it does not reset it; after day 7 it starts again at day 1.
- Rewarded ad: doubles run payout (x2.0), or a flat 1,000 Coins in the garage (max 5 a day), or doubles a calendar day. An ad may double a fixed reward, never randomise it.
- Event paints are earned free during an event, then go on sale for Coins (300 each) so nothing is lost for good and none is ever sold for real money.
- Tickets and crashes reduce the run's Coin payout in Time Trial and Shake the Tail (a fine, never below 0, never taking owned items).

**Sinks:** cars, upgrades (engine, handling, brakes, tyres), cosmetics (paints, wheels, stripes, plate frames, custom plates). No repair costs, no fuel, no consumables (these push spending and are not needed). Purchases above 10,000 Coins need a confirm step; no item costs more than 150,000 Coins.

**Unlock budget (everything unlockable with Coins only; GDD §7 and JSON):**

| Item group | Budget (Coins) | Notes |
|---|---|---|
| 3 starter cars: Nippy, Saunter, Errand | 0 | Free from first launch |
| Other cars (Longbox 5,000 up to Nightjar 32,000 and beyond) | per `cars.json` | First new car 5,000 (Longbox); The Zing 8,000; specials Hackney 12,000, Decker 15,000 (not ranked) |
| Upgrades | about 122,000 total | Per `cars.json` and upgrade curve (GDD accepts within 5% of my earlier 120,000, X-11) |
| Cosmetics | about 48,000 total | Paints 0 to 500 (20 paints), wheels 500 to 2,000 (16), stripes 1,000 (8), plate frames, custom plate 1,000 per car; accepted within 5% of my earlier 50,000 (X-11) |
| **Everything** | **about 350,000** | Total check lives in a qa test against the JSON |

**Hours-to-unlock targets** (a non-paying player, no ads, at about 10,000 Coins per hour; designer to tune by editing JSON):

| Milestone | Target |
|---|---|
| First new car | within 30 minutes of play |
| First meaningful upgrade | within 45 minutes |
| A mid-tier car | 2 to 3 hours |
| All cars | about 18 hours |
| Everything (cars, upgrades, cosmetics) | about 35 hours without ads; about 25 hours if the player doubles most runs with ads |

For comparison with spending (UK pack rates): 120,000 Coins is about 12 hours of play and costs GBP 9.99, so buying everything with packs would cost about GBP 30. This is the "saved time" trade and is stated honestly in the shop (the shop never claims a pack "unlocks the game").

Fairness checks (tests the qa-engineer can write against the JSON): no item is purchasable only with real money; the starter-pack car can also be bought with Coins; no Coin price exceeds a stated ceiling (150,000); total Coin sources over 35 hours of nominal play cover the total sinks.

### Daily rewards: decided (user, 2026-12-19)
No wheel and no random reward of any kind; the fixed 7-day calendar above replaces it. Reasons kept for the record: a spin wheel resembles casino spinning and risks the age-rating answers (simulated gambling is 13+ or 18+ in Apple's reference); the ICO says randomised rewards for children need risk assessment; a fixed calendar ("Day 4: 1,000 Coins") does the same retention job and is easy to explain. SECURITY rule 18 keeps it this way. The "wheel" in the cosmetics list means car rims only.

## Pricing

- Use Apple's standard price points; do not invent odd prices.
- **Base storefront: United Kingdom** (home market; prices include 20% VAT, so a clean GBP 2.99 or 4.99 is picked there). Accept Apple's equalised prices for the United States and every other storefront rather than setting prices by hand in v1 (simple, and Apple keeps them current for exchange rates and tax). Exception: in App Store Connect, look at the automatically generated prices for the US, Canada, Australia, Germany/France, Japan and India for each product and fix any that look odd (for example a price that rounds to an unusual number or a pack that ends up cheaper than a smaller one).
- I could not retrieve Apple's current price matrix, so the USD figures in Products are tier targets. Confirm each in App Store Connect before submission; correct this document with the actual points.
- Apple's UK prices include VAT, so the figures in Products' Net column already subtract it. US sales tax varies by state and is handled by Apple; US net is about price x 0.85 before any state tax.
- **Apple commission: enrol in the App Store Small Business Program** (15% instead of 30% while proceeds are under USD 1 million a year). It must be applied for: Account Holder in App Store Connect, Paid Apps agreement accepted, then the enrolment page. The reduced rate applies from 15 days after the end of the fiscal month of approval, so apply before launch. **The user must do this; I cannot.** All estimates here use 15%.
- Revenue forecast: not given. I found no citable conversion rates, eCPMs or retention for this genre (research §2.6), so any total would be invented. Instead, see the targets below, to be measured with real test traffic first.

## Measurement

No third-party analytics SDK (brief decision, and justified: not needed for v1). Sources: (a) **App Store Connect** (downloads, units sold per product, proceeds, retention, sessions and crash data from users who opted in), (b) the **AdMob dashboard** (impressions, fill, eCPM, per format), (c) **on-device event log** in `GameServices`: a local, anonymous counter store (no user id, no device id) used for TestFlight playtests and for a settings screen "Export my play stats" the user can share. Nothing is uploaded automatically. Event names are `snake_case`; parameters contain no personal data.

| Event | Params | Why | Target (hypothesis, no benchmark found) |
|---|---|---|---|
| `session_start` | `session_index`, `days_since_install` | Retention and session length | D1 return 30%+, D7 10%+ |
| `run_end` | `mode`, `route`, `duration_s`, `coins_earned`, `result` (finished, caught, offence, quit) | Economy pace, where players quit | Median duration 2 to 3 min |
| `quit_mid_run` | `mode`, `route`, `time_s`, `cause` | Churn points | Under 15% of runs |
| `coins_balance` | `balance`, `run_count` (sampled at menu) | Is anyone stuck or flooded? | No more than 10% of players stuck at under a car's price for over 3 sessions |
| `unlock` | `item_id`, `item_type`, `cost`, `hours_played` | Compare to hours-to-unlock table | Within 25% of the table's targets |
| `shop_open` | `from` (garage, menu, out_of_coins) | Shop access without nudges | Informational |
| `purchase_start`, `purchase_success`, `purchase_cancel`, `purchase_fail` | `product_id`, `price_tier` | Funnel; first purchase | Informational; investigate if fail rate exceeds 5% |
| `first_purchase` | `product_id`, `days_since_install`, `hours_played` | Time to first purchase | Informational |
| `ad_offered` | `placement` (double_coins, continue, daily, garage_coins), `loaded` | Fill and availability | Loaded at least 80% of the time |
| `ad_started`, `ad_completed`, `ad_closed_early` | `placement`, `format` | Opt-in rate | Rewarded opt-in at least 15% of offers; completion at least 85% of starts |
| `interstitial_shown` | `runs_since_last`, `secs_since_last`, `day_count` | Verify caps are honoured | Zero violations of the caps (a test, not a metric) |
| `ad_removed_purchased` | `ads_seen_before` | How many ads before removal | Informational |
| `daily_reward_claim` | `day_index`, `doubled` | Calendar retention | Informational |
| `settings_change` | `setting` (reduce_motion, haptics, controls) | Accessibility | Informational |
| `restore_purchases` | `result` | Restore reliability | 100% success on test accounts |

**When I would change course** (checked after the first 4 weeks with real data and at least a few thousand sessions; below that, nothing is statistically meaningful):
- Interstitials: if D1 retention is below 20% and quit rates rise after interstitials, lengthen caps or cut interstitials entirely and lean on rewarded.
- Rewarded opt-in below 10% of offers: the offer is not attractive; change the reward size, not the nagging.
- Players unlock everything faster than 20 hours (economy too generous) or fewer than 30% reach a second new car within 5 hours (too stingy): retune `economy.json`.
- Under 1% of players buy anything after 8 weeks: do not add pressure; consider a one-off premium variant or a cosmetics-only pack, and reconsider the whole model.
- Complaints about ads (reviews, support) after Remove Ads: fix restore and entitlement bugs first.

## Compliance risks (for security-compliance)

1. **Ad SDK is third-party code:** child treatment applied before any request; no IDFA; privacy manifest verified in the actual framework; data disclosure and App Privacy answers match; ad content categories blocked. (App Store guideline 5.1 family, ICO Children's Code.)
2. **Age rating 13+ (user decision):** contests make it 13+ (R-02). No loot boxes, no gambling, no simulated gambling, so purchases and ads must not raise it further. Answer the questionnaire accurately, including in-app purchases and advertising. Keep the competitive-features switch so a 9+ build stays possible (SECURITY §4a).
3. **No ATT (user decision):** the app must not track. Any SDK declaring tracking is blocked (R-01); AdMob is unapproved until its manifest is checked. Fallbacks: other network, or no ads in v1.
4. **UK Children's Code and ICO games tips (page under review):** high privacy default, no personalised ads, no nudges, any time-limited offer documented (we have none). DPIA before any ads or Game Center code ships. Open legal items: R-03 (UK/EU ePrivacy consent for ad SDK storage) and R-04 (US COPPA mixed audience), both for the user to take to a lawyer.
5. **UK consumer law (DMCC Act 2024 unfair commercial practices, in force 2025-04-06):** no false urgency, no direct exhortation to children to buy, clear prices including VAT, no drip pricing (the shop shows the final price up front). Exact statutory wording needs confirming.
6. **Real-money items in the game:** pack contents shown exactly; Coins have no cash value and cannot be traded; Remove Ads and Starter are restorable; refunds follow Apple's process.
7. **Number plates with a bad-word filter** (brief §5): purchasable cosmetics must not allow offensive text; this is a content-safety risk.
8. **Game Center leaderboards:** no purchased advantage in ranked boards (design rule above).
9. **Save tampering:** Coins and purchase flags are stored locally; a jailbreak could edit them. With no PvP economy and no server this is low risk, but entitlements must come from StoreKit 2 transaction checks, not only from the save file.
10. **Apple Small Business Program** is a user action; track it as a launch checklist item.
