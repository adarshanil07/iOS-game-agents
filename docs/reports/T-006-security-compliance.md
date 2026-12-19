# T-006 Compliance follow-up: shop spin-offs, 13+, no ATT, camera data, mode names
owner: security-compliance · 2026-12-19 · I flag legal risk; I am not a lawyer.
Rules are in `docs/SECURITY.md` (§1 rows 7-12, rules 4, 5, 8, 10-11b, 20, §4a, R-01, R-07, R-13 to R-15). This file has the reasoning and sources.

## 1. Shops: all spin-offs (user decision)

**Verdict: ok-with-conditions.** Removing every real shop name removes the permission process, the defamation risk for small shops, and the stale-name problem (T-005 §7a). What is left is the lookalike risk (T-005 §7b). Keeping the "colour feel" in the real location is the closest point to the line. UK Trade Marks Act 1994 s.10(3) protects marks with a reputation against "unfair advantage" even without confusion, and passing off covers get-up. So the checklist puts recognition on the building and place, and requires an original logo shape and typeface. Brand colours may only be similar, not exact.

New findings:
- **OSM carries real shop names and brands** (`name`, `brand`, `brand:wikidata`, `operator`). If the pipeline copies them into bundled level files, the real names ship inside the app even if they never show on screen. Rule 11b: strip these tags, and have QA search the built bundle for real names.
- Shops named after a person ("Ali's") are personal data. They become made-up names (checklist item 4).
- Pubs, petrol stations, car dealers and retail parks count as shops.
- The M11 section has none. The A406 has the highest-risk case: a famous big-box store (named in the git-ignored `secrets/security-shop-notes.md`, R-19).

Ask a lawyer (R-07) for a short look at the five most famous chain spin-offs before launch if the user can get free advice (e.g. IP clinic, IPO pre-application service). Otherwise shift those colours further.

Sources: Trade Marks Act 1994 s.10 https://www.legislation.gov.uk/ukpga/1994/26/section/10 · CDPA 1988 s.62 https://www.legislation.gov.uk/ukpga/1988/48/section/62 · UK IPO trade mark search https://trademarks.ipo.gov.uk/ipo-tmtext · Companies House https://find-and-update.company-information.service.gov.uk/

## 2. Age rating 13+ with a 9+ switch

**Verdict: ok.** This matches the T-005 recommendation (R-02, now resolved). The switch must be build-time (bundled config), not remote: we have no server, and remote config would be a new network data flow. Turning contests off for a 9+ build after launch is an age-rating change, so it is significant change item 1. Questionnaire answers are in SECURITY.md §4a.

## 3. No ATT prompt: what it means for AdMob (R-01)

**Verdict: ok, and stricter for ads.** With no ATT prompt, ATT status stays "not determined", IDFA reads as zeros, and the app may not track in Apple's sense. Apple's privacy manifest documentation says requests to the `NSPrivacyTrackingDomains` an SDK declares fail unless the user has granted ATT. So if the Google Mobile Ads manifest for the chosen version:
- declares `NSPrivacyTracking = true`, or
- lists tracking domains, or
- marks Device ID as used for tracking,

then the app's privacy label cannot honestly say "Data Not Used to Track You". That is a **block** on AdMob, not a label tweak. The options are:
- (a) an ad network whose manifest declares no tracking;
- (b) v1 with no ads (IAP only);
- (c) go back to the user about ATT.

I could not confirm the current Google manifest contents from public pages (search 2026-12-19). It must be read from the actual xcframework at the SDK-approval task. Banned in code: `NSUserTrackingUsageDescription`, `ATTrackingManager` and IDFA access.

Sources: Apple privacy manifest files https://developer.apple.com/documentation/bundleresources/privacy-manifest-files · Apple User Privacy and Data Use (tracking definition) https://developer.apple.com/app-store/user-privacy-and-data-use/ · Google data disclosure https://developers.google.com/admob/ios/privacy/data-disclosure · Google privacy strategies https://developers.google.com/admob/ios/ios14

## 4. Camera data (GDD Q5)

**Verdict: no official dataset of red-light, bus-lane or box-junction camera positions can be used. Use real road features (open data) plus designed camera placement.**

| Source | What it has | Licence / status | Usable? |
|---|---|---|---|
| TfL Transport Data Service (API portal) | Live feeds; no enforcement-camera feed | TfL licence (OGL v2.0 with TfL amendments) | No camera data in it |
| TfL ArcGIS hub: **TfL Yellow box junctions** (updated 2026-09-02) | Yellow boxes on TfL red routes (A406, A12, A13 are red routes). Not camera sites: "enforced ... either by on street Officer or CCTV camera" | TfL licence text ("licensed 'as is'") | **Yes, for box positions**, with TfL attribution, as a separate layer |
| TfL ArcGIS hub: **Bus Lanes** (updated 2026) | Bus lanes with a TRO and on-street infrastructure | "Open Government Licence", credit Transport for London | **Yes, for bus lanes**, separate layer |
| TfL ArcGIS hub: **Traffic Signals** (updated 2026-12-18) | One point per signal junction/crossing | "Open Government Licence", credit Transport for London | **Yes, for signal sites**, separate layer |
| London Datastore "Safety Camera Data for London" (1990-2012) | Fixed speed + red-light sites | Was CC BY; page now returns "You don't have permission to view this dataset" | **No**: withdrawn and 14 years stale |
| TfL FOI-2594-1920 "Safety Camera Locations Dec 2019" PDF | Speed and "Red and Speed on Green" sites with eastings/northings, incl. A406/A12/A13 | FOI disclosure. TfL states that disclosure gives no automatic right to re-use; re-use is by request under the Re-use of PSI Regulations | **No** without a written re-use licence; also 7 years stale, and has no bus-lane/box cameras |
| Met Police FOI disclosures (speed/red-light locations, 2023) | Location attachments | FOI disclosure, same re-use position | **No** without a re-use licence |
| Council pages (e.g. Lewisham, Enfield camera lists) | Bus-lane and box-junction camera sites per borough | "© [Council]"; no reuse licence | **No** without permission. Our boroughs (Redbridge, Waltham Forest, Enfield, Haringey, Newham) are patchy anyway |
| OpenStreetMap | Fixed speed cameras (`highway=speed_camera`), some `enforcement` relations | ODbL | **Yes** (re-confirmed) |

**TfL attribution (exact wording from the TfL Transport Data Service licence):**
- `Powered by TfL Open Data`
- `Contains OS data © Crown copyright and database rights 2016 and Geomni UK Map data © and database rights [2019]`

For the hub layers marked plain "Open Government Licence", I recommend adding `Contains public sector information licensed under the Open Government Licence.` and naming Transport for London.

The licence also requires following TfL's design and branding guidelines (no roundel, no TfL marks: already rule 7). It grants no right to suggest official endorsement, and the rights end automatically on breach.

**Conditions:**
- Keep each TfL layer in its own file and feature type (ODbL Horizontal Layers, T-005 §1). Do not merge TfL geometry into OSM-derived roads or cameras: OS-derived data is not ODbL-compatible.
- Registration on the TfL portal is a data-sharing step outside the repo. It needs the user's go-ahead (R-13). The ArcGIS hub downloads are public. Treat use as accepting the TfL licence anyway.

**Fallback (if the user prefers OSM only, or TfL use is declined):**
- Red-light cameras at OSM `highway=traffic_signals` stop lines.
- Bus-lane cameras on OSM `lanes:bus` / `busway` ways.
- Box-junction cameras at yellow boxes drawn as level design where OSM lacks them.
- All camera entries carry `source: design`. About screen: "Camera positions are illustrative and may not match real enforcement cameras."

**Optional legal route to real positions:** a free re-use request to TfL (FOI/open-data team) for current red-light camera sites on the four routes. It needs the user's go-ahead before anything is sent, and it would only matter if the user wants real red-light positions.

**OSM fixed speed cameras: re-confirmed ok.**
- Publishing fixed camera sites is lawful in the UK.
- ODbL credit is already in rule 5.
- Our camera points are a Derivative Database, so keep fixes in patch files.
- The level files currently mark direction as "unknown" (e.g. r1s1 cam1/cam2). Verify direction by allowed means (OSM `direction` tag, Mapillary as reference), never from Google Street View.
- Small note: `r2_a12_westbound.json` takes the junction order from Wikipedia (CC BY-SA). Facts only, reference use: fine, but verify against OSM and copy no text.

Sources: TfL Transport Data Service terms https://tfl.gov.uk/corporate/terms-and-conditions/transport-data-service · TfL Yellow box junctions https://www.arcgis.com/home/item.html?id=9d2418649ba24ea7a8f58ce21d1a5153 · TfL Bus Lanes https://gis-tfl.opendata.arcgis.com/datasets/0b276a1705ff43a9917c7b1fceb65c01/explore · TfL Traffic Signals https://www.arcgis.com/home/item.html?id=eb3465833022443ebe9964b0132bab8a · London Datastore safety camera data https://data.london.gov.uk/dataset/safety-camera-data-london · TfL FOI-2594-1920 https://tfl.gov.uk/corporate/transparency/freedom-of-information/foi-request-detail?referenceId=FOI-2594-1920 · TfL FOI copyright note https://foi.tfl.gov.uk/FOI-3524-2425/Your%20Right%20to%20Appeal%20&%20Copyright.pdf · Re-use of PSI Regulations 2015 https://www.legislation.gov.uk/uksi/2015/1415 · Met FOI https://www.met.police.uk/foi-ai/metropolitan-police/disclosure-2023/july-2023/locations-speed-traffic-cameras/ · Lewisham camera list https://lewisham.gov.uk/myservices/parking/anpr-parking-and-moving-traffic-camera-locations · OSM speed camera tag https://wiki.openstreetmap.org/wiki/Tag:highway=speed_camera · TfL safety cameras https://tfl.gov.uk/corporate/safety-and-security/road-safety/safety-enforcement-cameras

## 5. Mode names

| Name | Found | Verdict |
|---|---|---|
| **Slip Away** | iOS game "Slip Away" by Nanovation (2016, 4+, underwater dodging). US marks "SLIP AWAY"/"SLIPAWAY" (clothing; yacht-sales class 41) are dead. No game mark found. | **ok** as an in-game mode name. Not as the app name, subtitle or keyword: Apple 2.3.7 and confusion with an existing app. |
| **Shake the Tail** | No app, game or mark found (App Store, Steam, itch, Roblox web results). | **ok**, the cleanest. "Tail" (being followed) is mild slang, fine for 13+/9+. |
| **Out of Sight** | Starbreeze / The Gang horror game "Out of Sight" (May 2025, PC/console/Switch/VR). Hookline Games US filing OUT OF SIGHT for video game software (serial 79420414, filed 2025-02-06, Madrid, so it may extend to the UK/EU). | **avoid** as a name. Fine in plain gameplay text ("get out of sight to escape"). |

**App Store:** none of the three is a problem in itself. Keep metadata away from real-world evasion (Apple 1.4.4, R-11), and never use another app's name in keywords (2.3.7).

**Not done:** direct UK IPO and EUIPO searches. Both sites showed a captcha to automated requests. A human should run the UK IPO and EUIPO search for the chosen name in classes 9, 28 and 41 (R-15).

Sources: Slip Away (App Store) https://apps.apple.com/us/app/slip-away/id1103278932 · SLIP AWAY mark https://markinton.com/trademark/slip-away-77717604 · SLIPAWAY mark https://markinton.com/trademark/slipaway-85712146 · Out of Sight launch https://www.starbreeze.com/news/seeing-isnt-believing-out-of-sight-launches-today-step-into-the-shadows-on-pc-consoles-and-vr/ · Hookline Games marks https://trademarks.justia.com/owners/hookline-games-6255459 · Apple App Review Guidelines https://developer.apple.com/app-store/review/guidelines/

## 6. Actions for other owners (I do not edit these)

- **game-designer:**
  - `data/levels/*.json`: add `source: osm | design` to every camera.
  - Keep the real-shop list internal (not bundled).
  - Answer GDD Q5 with this verdict.
  - Pick "Slip Away" or "Shake the Tail".
- **technical-architect:**
  - Pipeline strips shop `name`/`brand`/`operator` tags (rule 11b).
  - Separate TfL layers.
  - Build-time contests switch (§4a).
- **art-audio:** spin-off designs follow rule 11a; CREDITS rows for any TfL layer.
- **qa-engineer:** bundle search for real shop names; test the contests switch both ways.
- **user:**
  - Go-ahead (or not) for TfL use/registration (R-13).
  - Human IPO/EUIPO search for the mode name (R-15).
  - Optional lawyer look at the top chain spin-offs (R-07).
