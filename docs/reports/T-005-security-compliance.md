# T-005 Early compliance review of the brief: long notes
owner: security-compliance · date: 2026-12-19 · input: docs/BRIEF.md v2 (§3, §4, §6, §7, §8, §9, Producer decisions), docs/MONETIZATION.md (draft, in review)

The short version (verdicts, rules for art and design, open risks) is in `docs/SECURITY.md`. This file holds the reasoning and sources.

I flag legal risk; I am not a lawyer. Where I say **ask a lawyer**, I mean the user should get qualified advice before relying on that point. With a £0 budget, free routes exist: the IPO's free IP audits/clinics, university law clinics, and the British Library Business & IP Centre.

## Verdict summary

| # | Item | Verdict |
|---|---|---|
| 1 | OpenStreetMap data (ODbL) | ok-with-conditions |
| 2 | UK road signs (OGL, Crown copyright) | ok-with-conditions |
| 3 | Mapillary / Wikimedia Commons photos | ok-with-conditions (CC BY-SA: reference only, never pixels in the game) |
| 4 | Real camera positions | ok-with-conditions |
| 5 | Fictional cars inspired by real ones | ok-with-conditions |
| 6 | Fictional police force inspired by the Met | ok-with-conditions |
| 7a | Real independent shop names and shopfronts | ok-with-conditions (switch to opt-in written permission; v1 default is fictional) |
| 7b | Chain lookalikes | ok-with-conditions |
| 8 | Ads, ATT, Children's Code, COPPA, UK/EU GDPR, Kids category, privacy manifest | ok-with-conditions (AdMob **not yet approved**; see 8.4) |
| 9a | 9+ rating with police evasion and cartoon crashes | ok-with-conditions (**9+ is at risk because of leaderboards; see 9.2**) |
| 9b | Daily reward **wheel** | **block** (use the fixed 7-day calendar already proposed in MONETIZATION.md) |
| 10 | Name and mode names vs "Lose Them" | ok-with-conditions |

---

## 1. OpenStreetMap data (ODbL)

**Sources:** ODbL 1.0 https://opendatacommons.org/licenses/odbl/1-0/ · OSMF Attribution Guidelines (adopted 2021-06-25, page revised 2026-09-10) https://osmfoundation.org/wiki/Licence/Attribution_Guidelines · Produced Work guideline https://osmfoundation.org/wiki/Licence/Community_Guidelines/Produced_Work_-_Guideline · Horizontal Map Layers guideline https://osmfoundation.org/wiki/Licence/Community_Guidelines/Horizontal_Map_Layers_-_Guideline

**Attribution.**
- Required elements: the word "OpenStreetMap" and an indication that the data is under the ODbL (a link to https://www.openstreetmap.org/copyright satisfies this). "© OpenStreetMap contributors" is accepted. For restyled data, "Map data from OpenStreetMap" is allowed.
- The guidelines have a section for **computer games and simulations**: credit may go on a startup splash screen, in the game view, on a credits page or in a menu. Splash text must be legible and stay up long enough to read (pop-ups may collapse after 5 s). If the first credit is short, put the full details somewhere easy to find.
- **Our wording:**
  - Splash/loading screen (at least 5 s or until dismissed, readable size and contrast): `Map data © OpenStreetMap contributors`
  - Settings > About > Data licences, plus `docs/CREDITS.md`: `Map data © OpenStreetMap contributors, available under the Open Database Licence (ODbL) 1.0: openstreetmap.org/copyright`, with a tappable link. The link opens in Safari only after a confirmation, because children may play (Children's Code).
  - Also: App Store description footer (one line) and the in-app credits screen.

**Produced Work or Derivative Database?**
- The rendered game (3D scene, what the player sees) is a **Produced Work**: it is not intended for extracting the data.
- Our processed road files (`data/levels/**`, lane graphs, junction geometry, camera points after any manual fixes) are a **Derivative Database**. They are a modified, structured copy of OSM data, and the game is a Produced Work made *from* that Derivative Database.
- ODbL 4.6 then applies: anyone who receives the game may ask for the Derivative Database, or "a file containing all of the alterations made to the Database or the method of making the alterations". Share-alike (4.4) means that, **if we publish** those files, it must be under ODbL.
- **Consequence for us.** Our road data files must be shareable under ODbL. They must never be mixed into one file with things we want to keep proprietary (gameplay tuning, art placement, scoring). The separation rule is the Horizontal Layers guideline: share-alike applies per feature type. A feature type that is entirely ours (prop placement, traffic spawn points, police patrol routes, scoring zones) stays ours. A feature type that mixes OSM and non-OSM data (e.g. we add speed cameras that OSM lacks, or correct lane counts) must be shared.
- **Cheapest compliant path (£0):**
  1. Make the OSM import a scripted pipeline (OSM extract + script = "method of making the alterations").
  2. Put every manual geometry/attribute fix in a separate `data/levels/<route>/osm-patches.*` file in a documented format.
  3. Offer "the OSM extract date + pipeline script + patch files" on request. The credits screen tells players how to ask (a contact URL/email).
  4. Even better: contribute factual corrections upstream to OSM. They then stop being our derivative changes. Editing OSM must follow OSM's rules: no Google/Street View sources. Mapillary is an allowed source for OSM editing.
- Publishing anything outside the repo (e.g. a public data repo) needs the user's go-ahead. Offering the data on request is enough under ODbL 4.6.

**Other notes.**
- Keep the OSM extract date and the Geofabrik/Overpass source in `docs/CREDITS.md`.
- Do not import data from other map sources (Google, Apple Maps, OS MasterMap, HERE, TomTom, proprietary camera databases) into the same files: licence conflict, and the brief bans Google.
- OS OpenData products (OGL) would be compatible, but adding them mixes licences. Ask me first.

## 2. UK road signs (OGL, Crown copyright)

**Sources:** https://www.gov.uk/guidance/traffic-sign-images · OGL v3.0 https://www.nationalarchives.gov.uk/doc/open-government-licence/version/3/ · TNA attribution guidance https://www.nationalarchives.gov.uk/information-management/re-using-public-sector-information/uk-government-licensing-framework/open-government-licence/copyright-notices-attribution-statements/ · OGL exceptions https://www.nationalarchives.gov.uk/information-management/re-using-public-sector-information/uk-government-licensing-framework/open-government-licence/exceptions-to-ogl/

gov.uk says the sign images may be reproduced free and without permission if they are **reproduced accurately**, **not used in a misleading context**, used responsibly, and accompanied by **a statement that they are Crown copyright**.

**What "reproduced accurately" means for us:**
- Shape, colours, border, symbol and legend layout match the official artwork (start from the gov.uk EPS/JPG, or from TSRGD 2016 diagrams). Simplify only by lowering resolution or texture size, never by redrawing symbols in our own style.
- A sign means the same thing in the game as on the real road. The speed-limit roundel at a place shows the real limit there (brief §2 already requires this).
- Use only legal sign values (20, 30, 40, 50, 60, 70 mph and national speed limit; real temporary-limit values for roadworks). No joke signs, no invented symbols in official sign style, no "funny" text on sign blanks.
- Direction signs with place names: the legend layout follows the real sign, in the Transport typeface (see open risk R-08 on licensing that font).
- "Misleading context": signs appear only on the in-game road, never as UI decoration that could be mistaken for real guidance, never in marketing implying official endorsement (OGL non-endorsement condition).

**Required statement** (credits screen and `docs/CREDITS.md`):
`Traffic sign images © Crown copyright. Contains public sector information licensed under the Open Government Licence v3.0.` Link to the OGL v3.0 URL above.

**Not covered by OGL:** departmental or public-sector logos, crests, the Royal Arms, military insignia, trade marks and design rights. So **TfL's roundel, the Met crest, any police crest, the Royal Arms or crown devices are not usable under OGL**, even when they appear on or near signs (e.g. TfL bus stop flags, "Red Route" branding with TfL logo). Replace them with fictional or blank equivalents.

## 3. Mapillary and Wikimedia Commons photos

**Sources:** Mapillary licence page (403 to automated fetch; terms summarised from its help centre and terms of use, https://help.mapillary.com/hc/en-us/articles/115001770409 and https://www.mapillary.com/terms) · Creative Commons FAQ https://creativecommons.org/faq/ · Commons freedom of panorama https://commons.wikimedia.org/wiki/Commons:Freedom_of_panorama · CDPA 1988 s.62 https://www.legislation.gov.uk/ukpga/1988/48/section/62

- Mapillary images are **CC BY-SA 4.0**. Commercial use is governed by an extra Section 12 of Mapillary's terms, which I could not read (403). **Treat Mapillary as look-only reference.**
- **Looking at a photo to model a building's shape, colour and layout** does not copy the photo's creative expression. That is fine from any source that we may legally view, including Mapillary and Commons. Record the reference URLs in the asset's row in `docs/CREDITS.md` ("reference only").
- **Using pixels from a photo** (textures, decals, projected facades) makes the texture an adaptation of the photo:
  - CC BY-SA: the adapted texture must be released under CC BY-SA. In practice it must be freely available, and the share-alike reach into a combined app is unsettled. CC BY-SA also conflicts with the user's £0 licence list (CC0 / CC-BY / OGL / ODbL). **Rule: no pixels from CC BY-SA sources in the game.**
  - CC0 / public domain: allowed. Credit anyway.
  - CC BY 4.0: allowed with title, author, source, licence (TASL) in `docs/CREDITS.md` and the in-app credits.
    - CC 4.0 licences forbid applying "effective technological measures" that restrict the licensed rights. App Store FairPlay encrypts the executable, not bundled resources, so the risk is low.
    - To be safe, keep the source link for every CC BY asset in the credits so the original stays freely reachable.
- **Freedom of panorama (UK, CDPA s.62)** lets anyone photograph and depict *buildings, sculptures and works of artistic craftsmanship* permanently in public. It does **not** cover 2D works such as murals, graffiti, posters, billboards, shop logos or signwriting. So the photo is not the only issue: **2D artwork visible in a photo must not be reproduced**.
- **People and number plates** in any reference photo: never copy faces, real number plates, or identifiable people into textures (UK GDPR; Mapillary blurs them, Commons often does not).
- **Commons file licences vary per file** (CC0, CC BY, CC BY-SA, GFDL, PD). Check the file page, not the category.
- Google Maps / Street View: banned by the brief, and Google's terms forbid it anyway.

## 4. Real camera positions (speed, average speed, red light, bus lane, box junction)

**Sources:** Apple App Review Guidelines (last updated 2026-10-16) 1.4.4, 1.4.5, Section 5 intro https://developer.apple.com/app-store/review/guidelines/ · TfL safety cameras https://tfl.gov.uk/corporate/protecting-our-network/road-safety/safety-enforcement-cameras · TfL FOI-1451-2021 https://tfl.gov.uk/corporate/transparency/freedom-of-information/foi-request-detail?referenceId=FOI-1451-2021

**UK law.**
- Publishing the location of fixed enforcement cameras is lawful in the UK. Fixed sites are signed on the road (the camera sign is itself an OGL traffic sign), and GPS camera-alert apps are sold openly in the UK App Store (e.g. CamerAlert). Radar/laser jammers are illegal; a game is neither.
- **Caution:** TfL has withheld some camera locations under FOI s.31 (law enforcement), so a complete official list is not public. **Use only camera positions that are public in OSM** (or that a contributor adds to OSM from lawful sources). Do not use FOI-withheld data, scraped commercial camera databases (PocketGPS, CamerAlert, Waze), or anything marked "not for redistribution". Those are also database-right problems.
- Bus-lane and box-junction cameras are council/TfL CCTV and are sparsely mapped in OSM. Where OSM has no data, **place them plausibly as game design** (fiction, not data). Do not label them as real positions in the game or marketing.
- Mobile camera vans: the brief already randomises them per run. Keep it that way: never model real van pitches.

**Apple.**
- 1.4.4 targets real-world apps ("Apps may only display DUI checkpoints that are published by law enforcement agencies, and should never encourage drunk driving or other reckless behavior such as excessive speed").
- Section 5's intro rejects apps that "solicit, promote, or encourage criminal or clearly reckless behavior".
- Fictional driving games with speeding and police chases (Need for Speed, Traffic Racer, Asphalt) are on the App Store, so the genre is acceptable. The risk is in **framing**:
  - The game must not use device location and must never work as a real-world camera alert or a "learn the cameras on your commute" tool.
  - Store metadata must not market real camera knowledge ("know every camera on the A406!") or real-world evasion.
  - Daily challenges and copy are in-game only. Nothing like "try this on the real North Circular" (1.4.5).
  - Clean Licence mode, which rewards obeying limits, is a positive point for review notes.
  - Add a one-line loading tip rotation that includes "In real life, always drive within the limit." This is good practice and cheap.

## 5. Fictional cars inspired by real ones

**Sources:** Apple 5.2.1 https://developer.apple.com/app-store/review/guidelines/ · EU Design Regulation (EU) 2024/2822 (virtual products and digital files can infringe registered designs; in force from 2025-05-01), summary https://www.hsfkramer.com/notes/ip/2025-05/eu-design-reform-begins-key-provisions-of-eu-regulation-2024-2822-effective-from-1-may · UK Registered Designs Act 1949 / CDPA unregistered design right · AM General v Activision (US, 2020) and Saber v Oovee (US, 2022) on vehicles in games https://www.dorsey.com/newsresources/blogs/tmca/2022/11/in-the-eyes-of-the-law-driving-simulation-games-ar · London Taxi Corp v Frazer-Nash [2017] EWCA Civ 1729 (classic black-cab shape trade marks held invalid).

**Why it matters.**
- Carmakers hold registered designs (25 years in the UK/EU) on body shapes, lights and grilles, and trade marks on names, badges and some shapes and grilles.
- Since 2025 the EU design regime expressly covers **digital/virtual products and digital files embodying a protected design**. A 3D car in a game that gives the "same overall impression" to an informed user as a registered car design is a real infringement risk in the EU.
- US cases have protected games, but UK/EU law has no First Amendment-style defence.
- Most licensed car games pay carmakers. We cannot, so **we must be clearly different, not "nearly the same with the badge off"**.

**What to avoid (features carmakers treat as identity):**
- Grille signatures: BMW kidney, Audi single-frame, Alfa trilobe/scudetto, Jeep 7-slot, Rolls-Royce Parthenon, Lexus spindle, Bentley mesh with wings, Mercedes star-in-grille.
- Light signatures: Volvo "Thor's hammer", BMW angel eyes, Porsche 4-point DRL, Audi sequential bar, Mustang tri-bar tail lights, Lamborghini Y-lights, Tesla light bar.
- Silhouettes and details: Porsche 911 flyline, VW Beetle, Mini (round lights + floating roof + clamshell bonnet), Fiat 500, Land Rover Defender, Jeep Wrangler, Hummer, Lamborghini wedge, Ferrari side intakes, Countach/Revuelto, BMW Hofmeister kink.
- Mascots and ornaments: Spirit of Ecstasy, Jaguar leaper, Mercedes star, Peugeot lion, any badge-like emblem in a real badge's position and shape.
- Real names, near-names and model codes ("Porch", "Ferrara", "M3", "A45", "GTI", "RS"), manufacturer colour names ("Rosso Corsa", "British Racing Green" is generic and fine).
- Lose Them uses real cars (Revuelto, Chiron, A45 S, 735 LA). Do not reproduce those specific cars in any form.

**Specials.**
- **Black cab:** the classic FX4/TX shape trade marks were invalidated in 2017. A rounded, upright London-style cab is fine. Do not copy the LEVC TX front (grille, round lamps with wraparound, LEVC badge) and do not use "LEVC", "TX", "Fairway", "Hackney Carriage" badges or the TfL roundel/licence plate design.
- **Bus:** a generic red double-decker is fine. **No TfL roundel, no "Transport for London"/"London Buses" wording, no "Routemaster" name, no copy of the New Routemaster's asymmetric swept glazing, no operator logos (Arriva, Go-Ahead, Stagecoach, Metroline, First), no Johnston typeface** (TfL owns it).
- **Delivery vans and traffic liveries:** no Royal Mail red-plus-cypher, Amazon, DPD, Evri, DHL, UPS, Tesco, Ocado, Openreach, British Gas or other real liveries. Use fictional companies (see the chain rules, §7b).

**Per-car review checklist** (art-audio fills it in, I review, then the user approves):
1. Concept sheet with front, side, rear and three-quarter views.
2. "Inspired by" list: name the real cars, and take features from **at least three different real models from at least two makers**, so no single car dominates.
3. Silhouette test: show the side silhouette and the front view, without context, to three people. If anyone names one specific real model, redesign that view.
4. Front: grille shape, headlamp shape and DRL graphic are original (none from the avoid list).
5. Rear: tail-lamp graphic is original.
6. Badge: our fictional maker's badge only, a shape that is not a real badge's (no stars, rings, lions, bulls, horses, propellers, wings, shields with prancing animals).
7. Name: fictional maker and model name, checked on UK IPO, EUIPO and USPTO for class 12 (vehicles), 9 and 28 (games) clashes. Avoid real model codes and alphanumerics.
8. Number plate: fictional format (see art rule 12). No real registrations.
9. Colours named in our own words.
10. Engine sound: original or CC0/CC BY, never sampled from a specific real car video.
11. Record the result in `docs/reports/car-review-<car-id>.md` and the source row in `docs/CREDITS.md`.

## 6. Fictional police force inspired by the Met

**Sources:** Met IP page (403 to automated fetch; content from search results) https://www.met.police.uk/advice/advice-and-information/f/af/filming/using-ip/met/using-met-intellectual-property/ · MOPAC "police.uk" trade mark disclosure https://www.london.gov.uk/programmes-strategies/mayors-office-policing-and-crime-mopac/mopac-governance-and-decision-making/mopac-disclosure-log/policeuk-trademark · OGL exceptions (crests, Royal Arms) above · Battenburg markings background https://en.wikipedia.org/wiki/Battenburg_markings

**What the Met claims.** The Met says its logo, uniforms, cap badges, royal crest and **vehicle liveries** are its copyright, and depicting the Met may need an IP agreement and a fee. MOPAC manages about 30 registered trade marks. London Fire Brigade (a comparable body) says it has never licensed its IP for video games. **Assume the Met will not license us, and stay clearly fictional.**

**Safe (with our own execution):**
- A blue-and-yellow (or blue-and-fluorescent-yellow) high-visibility chequer on the sides. The Battenburg pattern was designed for the Home Office as a visibility standard and is used by UK forces, ambulances and others. Road vehicle regulation restricts who may use it on real roads, which does not apply in a game. I found no trade mark or design registration on the pattern itself. **Use our own proportions and layout** (block size, rows, where the chequer stops).
- The word **POLICE** in our own typeface. It is a generic word.
- Blue light bars and flashing blue lights.
- A two-tone (hi-lo) and wail/yelp siren, recorded or synthesised by us or sourced CC0/CC BY. Never ripped from TV, film or YouTube.
- Sillitoe-style chequer bands on caps or vehicles as a generic UK cue.
- An original force name, crest and logo that are not confusingly close to any real UK force.

**Not allowed:**
- The names "Metropolitan Police", "Met", "MPS", "Scotland Yard", "New Scotland Yard", "City of London Police", "British Transport Police", "London Police" (too close to City of London Police), "police.uk", "Police Scotland", or any of the other 40+ UK force names.
- The Met crest (Brunswick star with St Edward's Crown) or **any Brunswick star**: many real forces use it.
- **Any crown or Royal Arms element** in our crest. The OGL excludes these, and misleading use of royal arms is an offence (Trade Marks Act 1994 s.99).
- An exact copy of the Met's current car layout: the specific combination of half-Battenburg band + POLICE lettering position + crest on bonnet/doors + roof markings.
- Real call signs or fleet-number formats used by the Met (e.g. roof codes), real force phone numbers other than 999, and real officers' names or likenesses.
- Real police vehicle models with their badges (this falls under the car rules, §5).
- Any on-screen arrest, handcuffs, weapons, Tasers, batons or PIT/ram manoeuvres (brief §7 tone; also keeps the cartoon-violence answer low).

**Police design approval checklist (for the user, brief §12):**
1. The force name is fictional and searched on UK IPO, EUIPO and USPTO (classes 9, 28, 41) and on the web. No real UK or foreign force uses it.
2. The crest has no crown, no Brunswick star, no Royal Arms and no real force's symbol. It reads as fictional at a glance.
3. The livery uses our own chequer layout and colours, POLICE in our own font, and our crest. Put it side by side with a real Met car: a Londoner would say "UK police car", not "that's the Met".
4. The vehicles pass the §5 car checklist.
5. Sirens and radio chatter are original or CC0/CC BY, with credits.
6. "Caught" is a cheerful end screen: no handcuffs, no force.
7. Unmarked cars and camera vans use fictional liveries. Unmarked cars are plain fictional cars with hidden lights.
8. The store screenshots show our police and are suitable for 4+ viewing (Apple 2.3.8).

## 7a. Real independent shop names and shopfronts

**Sources:** CDPA 1988 s.62 (above) · UK passing off (goodwill, misrepresentation, damage; e.g. Fenty v Arcadia [2015] EWCA Civ 3 https://www.judiciary.uk/wp-content/uploads/2015/01/fenty-others-v-arcadia-others1.pdf) · Trade Marks Act 1994 s.10 · Apple 5.2.1 · UK IPO trade mark search https://trademarks.ipo.gov.uk/ipo-tmtext · Companies House https://find-and-update.company-information.service.gov.uk/

**Risk analysis.**
- **Trade mark:** showing a shop's name as scenery in its real location is unlikely to be trade mark "use in relation to goods or services". The risk is small but not zero, especially for registered marks and in marketing images.
- **Passing off:** this needs goodwill, a misrepresentation (e.g. implying the shop endorses or is linked to the game) and damage. A neutral, accurate depiction is low risk. A negative portrayal (crashes into it, police raids, jokes) is higher risk and adds **defamation/malicious falsehood** risk for a small identifiable business.
- **Copyright:** shop *names* have no copyright, but **logos, signwriting artwork and shopfront graphics are 2D artistic works**, and s.62 freedom of panorama does not cover 2D works. Copying a logo into a texture copies a copyright work.
- **Personal data:** some independent shops are named after their owner (e.g. "Ali's", "Mario's Café"). That is personal data under UK GDPR, which is low risk but another reason to get consent.
- **Practical risk:** small shops change hands and names often, so the game goes stale and a new owner may object. Each removal is an app update (and possibly a store-screenshot change).
- **Process cost:** checking dozens of shops on a £0 budget is real work for little gameplay value.

**Recommendation for v1:** **use fictional names for all shops by default.** Keep the building shape, shop type, colour feel and layout so locals recognise the place (brief §2 realism is met through architecture, not signage). Add a real independent shop **only opt-in, with the owner's written permission**: an email reply is enough, kept in a private store (not the repo), with a reference ID in `docs/CREDITS.md`. This replaces the brief's opt-out "remove any that objects" approach, which leaves us exposed until someone notices. **The user decides**: this changes brief §8.

**If the user still wants real independents, the per-shop check is:**
1. Record the name exactly as on the shopfront, address and OSM node/way ID.
2. Search the UK IPO trade mark register (exact and similar words, classes 29, 30, 35, 43). Also search EUIPO and WIPO Global Brand Database. **If any registered mark matches, the shop is removed** unless the owner gives written permission.
3. Search Companies House and the web to check whether the name is part of a chain or franchise (if so, it falls under the chain rules, §7b).
4. Get written permission from the owner (template email from growth-liveops, reviewed by me). No reply means no real name.
5. Signage rule: the name is drawn as **plain lettering in our own licensed font**. Do not copy the logo, mascot, artwork or a photo of the fascia.
6. Content rule: no negative portrayal (no damage, police raids, joke products, mocking text). Crash contact with the building plays the generic bump, nothing specific to the shop.
7. Log it in `docs/CREDITS.md` (shop name, address, IPO search date and result, permission reference, date) and in the list the user approves (brief §12).
8. Takedown: if an owner objects later, replace the name with a fictional one in the next update. The pipeline must allow that as a data change.

## 7b. Chain and franchise lookalikes

**Sources:** Trade Marks Act 1994 s.10(2)-(3) (similar marks; marks with a reputation) · passing off · Apple 5.2.1.

Big chains have registered word marks, logo marks and often **colour marks and get-up** (e.g. Cadbury purple disputes, Tesco and Sainsbury's colour schemes), and they enforce them. Lookalikes are a well-known trope (GTA), but our brief's realism goal pushes toward "close enough to recognise". That is exactly the zone where s.10(3) (taking unfair advantage of a reputation) bites.

**Rules:**
1. The name is original, and not a pun, misspelling or sound-alike of the real one (no "Tesko", "Greg's", "Macdonalds", "Costa-lot", "Sainsbury's"-style). Search it on UK IPO for classes 35, 43 and 9/28.
2. Change **at least two of three** from the real brand: primary colour, logo shape, typeface. Never keep the real combination of colour + logo shape together.
   - Examples to avoid: blue-and-yellow box (IKEA), red-and-yellow arches (McDonald's), orange (Sainsbury's), blue/red stripes (Tesco), yellow-on-blue circle (Lidl/Aldi), maroon cup (Costa), green siren roundel (Starbucks), blue-and-yellow bakery (Greggs), green/yellow shell (Shell, BP).
   - The A406 at Meridian Water/Tottenham passes the large IKEA store: render it as a big box in **different** colours with a fictional furniture brand.
3. No real slogans, mascots, product names or packaging designs.
4. No disparaging parody (e.g. "Greedy Burger" with a copied look). Neutral, cheerful fictional brands only.
5. Petrol stations, banks, supermarkets and fast food are the highest-enforcement categories, so be most careful there.
6. Billboards and posters carry fictional ads for in-game fictional brands only. Never real ads or real films/products.

## 8. Ads, ATT, UK Children's Code, COPPA, GDPR, Kids category, privacy manifest

**Sources:** ICO games tips https://ico.org.uk/for-organisations/childrens-code-hub/top-tips-for-games-designers-how-to-comply-with-the-children-s-code · ICO Age Appropriate Design Code https://ico.org.uk/for-organisations/uk-gdpr-guidance-and-resources/childrens-information/childrens-code-guidance-and-resources/ · Apple 1.3, 5.1.1, 5.1.2, 5.1.4 · Apple third-party SDK requirements https://developer.apple.com/support/third-party-SDK-requirements/ · Google Mobile Ads data disclosure https://developers.google.com/admob/ios/privacy/data-disclosure · AdMob targeting/age treatment https://developers.google.com/admob/ios/targeting · AdMob EEA/UK consent https://developers.google.com/admob/ios/privacy/gdpr · FTC amended COPPA Rule (in force 2025-06-23, compliance 2026-04-22) https://www.federalregister.gov/documents/2025/04/22/2025-05904/childrens-online-privacy-protection-rule · CPC Key Principles on in-game virtual currencies (2025-03-21) https://commission.europa.eu/news-and-media/news/european-commission-hosts-stakeholders-talks-application-cpc-networks-key-principles-games-virtual-2025-06-03_en · Brazil ECA Digital (Law 15.211/2025, in force 2026-03-17) https://www.gov.br/anpd/pt-br/assuntos/eca-digital/eca-digital-english

### 8.1 Audience
- **UK Children's Code:** a cartoon London car game inspired by a Roblox game is "likely to be accessed by children" (ICO: "Just because the game isn't aimed at children, doesn't mean they won't want to play it"). **The Code applies.** Standard 2 expects a **DPIA**. Use the ICO's sample DPIA, owner security-compliance, before T-003 code that touches ads or Game Center ships.
- **COPPA (US):** a 9+ cartoon game is plausibly "mixed audience" under the amended Rule. Treating **every player as a child for ads** (MONETIZATION.md) is the right answer:
  - contextual ads only, no persistent identifier used for behavioural ads, no third-party sharing for targeted ads;
  - persistent identifiers only for "support for internal operations" (frequency capping, fraud).
  - **Ask a lawyer** before US launch whether a neutral age screen is also needed. The amended Rule's mixed-audience definition expects operators to determine age before collecting personal information, with narrow exceptions.
- **UK GDPR / EU GDPR (Art. 8):** no consent-based processing of children's data. With child treatment, AdMob's UMP SDK does not show a consent form and Google serves non-personalised/limited ads.
  - **Open legal question (ask a lawyer):** UK PECR / EU ePrivacy require consent for non-essential device storage/access. Whether limited ads under child treatment with no consent are fully compliant is unclear. Google's documentation describes the behaviour, not the law.
- **Apple Kids category:** we are **not** in it. Do not tick "Made for Kids". It is irreversible once approved, and Kids-category rules (1.3, 5.1.4) would ban AdMob unless it is a documented kids-safe network with human-reviewed creatives. Being outside the category does not remove the Children's Code or COPPA duties.

### 8.2 ATT
- I agree with the monetisation plan: **if nothing tracks, do not show the ATT prompt** and answer "No tracking" in the App Privacy label. Showing a tracking request to a likely-child audience when we do not track is a needless nudge (ICO).
- The brief's "include ATT" is satisfied as: code path present and tested, never triggered in v1. Any future tracking must show ATT before it starts and is a significant change (see SECURITY.md).

### 8.3 Age assurance for "no personalised ads under 18"
- v1: **no age question; everyone gets child treatment.** This needs no age data, is "high privacy by default", and avoids a bypassable age gate.
- **Declared Age Range API (Apple):** use it read-only where eligible (iOS 26.2+, regions where Apple supplies age signals, e.g. Texas) to meet state-law developer duties. Do **not** use it to unlock personalised ads in v1. The architect must check the minimum iOS (see SECURITY.md, age laws).

### 8.4 Third-party SDK: Google Mobile Ads (AdMob): NOT YET APPROVED
Conditions for my approval (separate T-task once T-003 sets the module):
1. **Inspect the exact SDK version's bundled `PrivacyInfo.xcprivacy`** and generate Xcode's privacy report. A developer reported that Google Mobile Ads 13.11.0 declares Device ID as **linked and used for tracking**, regardless of ATT (https://support.google.com/admob/thread/478433775). If the shipped manifest declares tracking or tracking domains, our "no tracking" label and no-ATT plan must be reconciled before submission: confirm with Google's docs that child treatment disables it, or choose another network. **This is the main open item for ads.**
2. Child treatment (`ageRestrictedTreatment = .child`, or the current equivalent) is set **before** `MobileAds.shared.start` and on every request. UMP is configured with under-age-of-consent. No SDK network call happens before this is set (verify with a proxy capture during QA).
3. AdMob blocking controls: block sensitive categories (gambling, dating, alcohol, politics, religion, weight loss, cosmetic procedures, "get rich", social casino). Max ad content rating **G** (MA/T off). Rewarded/interstitial creatives must be suitable for a 9+ audience.
4. No mediation, no extra adapters in v1 (fewer data flows).
5. App Privacy label answers come from Google's data-disclosure page for that SDK version plus the Xcode privacy report:
   - expected: Coarse Location (IP), Device ID, Product Interaction, Advertising Data, Crash and Performance Data;
   - all for Third-Party Advertising/Analytics, **not used for tracking** (if confirmed in condition 1).
6. Privacy policy (required for every app, Apple 5.1.1(i)) names Google as an ad processor, states child treatment for all players and links Google's policy. Hosting needs the user's go-ahead (free option: GitHub Pages).
7. Ads never appear while driving, on results-before-input, or next to buy buttons (MONETIZATION.md already does this). No ads in the first session's tutorial.
8. Remove-ads purchase disables banners and interstitials. Rewarded ads stay optional and available: say so on the purchase screen (Apple 2.3/3.1 accuracy; CMA).

### 8.5 Spending, virtual currency and consumer law (UK/EU)
- **UK:** DMCCA 2024 gives the CMA direct fining powers (up to 10% of turnover) from April 2025. The banned practice "direct exhortation to children to buy" carries over from the CPRs. MONETIZATION.md's no-nudge list matches this. Keep it.
- **EU CPC Key Principles (non-binding but enforcement-guiding):**
  - show the real-money price next to every Coin price in the shop (or at least at the point of purchase);
  - avoid pack sizes that force leftover Coins;
  - no time pressure;
  - no consumer-right waivers for Coin purchases. Players cannot waive withdrawal rights for virtual currency, so handle EU refunds via Apple and do not claw back beyond the Coin balance.
- **Brazil ECA Digital:** loot boxes banned in games likely to be accessed by minors. We have none: keep it that way (no paid or ad-funded random rewards).
- Coin pack refunds (StoreKit 2 revocation): subtract the refunded Coins down to a floor of 0. Never remove an owned car (brief §5).

## 9. Age rating (Apple questionnaire)

**Source:** Apple age rating values and definitions https://developer.apple.com/help/app-store-connect/reference/age-ratings and https://developer.apple.com/help/app-store-connect/manage-app-information/set-an-app-age-rating/

**Mapping from Apple's reference (global):**
- Cartoon or Fantasy Violence: Infrequent 9+, Frequent 13+.
- Realistic Violence: Infrequent 13+.
- Simulated Gambling: Infrequent 13+, Frequent 18+. **Australia: any simulated gambling is R18+.**
- **Contests: Infrequent 4+, Frequent 13+.** Apple defines Contests as "Events that allow users to compete with one another for rankings, rewards, or the achievement of personal goals", which includes skill-based competitions.
- Loot Boxes: 9+ (Australia 16+).
- Advertising, Messaging and Chat, User-Generated Content: listed at 4+ globally (Brazil maps advertising and messaging to its A12 tier).
- Mature/Suggestive Themes: Infrequent 9+. Profanity or Crude Humour: Infrequent 9+.

### 9.1 Police evasion and cartoon crashes
Cartoon/fantasy violence, **Infrequent** (bumps, spins, chases; no injury, no weapons) gives **9+**. Escaping police could arguably be counted as "mature themes, infrequent", which is also 9+. Answer conservatively: Cartoon Violence = Infrequent. Do not answer "None": cars bump police cars and roadblocks. Keep it infrequent and mild: no ramming rewards, no destruction showcase, no "takedown" scoring against police.

### 9.2 Leaderboards and challenges: the 9+ target is at risk
- Game Center leaderboards per route and mode, daily/weekly challenges and medals match Apple's "Contests" definition (rankings, rewards, personal goals).
- If every run feeds a leaderboard and challenges run daily, the honest answer is **Frequent, which gives 13+**.
- Options for the user:
  - **(A) accept 13+.** This also makes the children's-privacy position simpler, though the Children's Code still applies to 13-17s.
  - **(B) keep 9+** by making contests genuinely infrequent: leaderboards opt-in behind a menu, not on every results screen; no daily ranked events; challenges framed as personal goals and kept weekly. Then answer "Infrequent".
- Apple does not define the frequency boundary, so (B) carries review/regulator risk (2.3.6: mis-rating "could trigger an inquiry from government regulators").
- **My recommendation: (A) plan for 13+, unless the user values 9+ more than daily leaderboards.** game-designer and monetization-strategist must reconcile this before the Concept checkpoint.

### 9.3 Daily reward wheel: block
- A spinning wheel with random prizes is the textbook look of simulated gambling, even when free.
- If it counts as simulated gambling: **13+ globally and R18+ in Australia** (and Korea may need a GRAC number).
- An 18+ rating also triggers adult-confirmation gating in some countries.
- Whether Apple would classify a free wheel this way is not stated anywhere I found. That uncertainty is the reason to drop it.
- **Use the fixed, visible 7-day calendar** from MONETIZATION.md. If the user insists on a wheel, it comes back to me as a design change with the questionnaire answer, not as an assumption.
- Rewarded ad "double today's reward" on a fixed reward is fine (deterministic, shown in advance).

### 9.4 Other questionnaire answers (provisional)
- No messaging/chat, no UGC shared to others in v1 (custom number plates stay on device: art rule 13).
- Unrestricted web access: No.
- Advertising: Yes.
- Loot boxes: No.
- Gambling: No.
- In-app controls: none (parental controls are Apple's Screen Time).
- Re-answer at every release audit and after any feature change (SECURITY.md "significant changes").

## 10. Name and mode names vs "Lose Them"

**Source:** Roblox page https://www.roblox.com/games/82419586468809/Lose-Them (creator AK Development Studios; levels M11, A406, A12, Chigwell, Limehouse Tunnel, Park Royal Heist; modes Solo, Duo, Tournament, Survival, Rico's Quest, Daily Wheel; currencies/rewards Tokens, Cash, XP, Wraps; real cars and guns) · Apple 4.1(b)-(c), 5.2.1.

**Constraints for growth-liveops and game-designer:**
1. The game name and any mode name must not contain "Lose Them" or a near variant: "Lose 'Em", "Lost Them", "Loose Them", "Lose Em London", "Lose The Police", or any "Lose + pronoun" or "Lose" as a leading word. Avoid "Them" as a title word too.
2. Do not use their mode names as our mode names: "Survival", "Tournament", "Duo", "Daily Wheel", "Rico's …", "Heist". Do not use their level names as level titles ("Limehouse Tunnel", "Park Royal Heist", "Chigwell"). Road numbers (M11, A406, A12) are geographic facts and fine, but our level titles should be our own (e.g. "North Circular: Charlie Brown's to Edmonton").
3. Currency must not be "Tokens" or "Cash". "Coins" is fine.
4. **No reference to Lose Them, AK Development Studios or Roblox** in the app, store listing, keywords, screenshots, ads or press text (Apple 4.1(c), 5.2.1, 2.3.7 keyword rules). Internal docs may mention it as inspiration.
5. The UI layout, HUD, icons, menus and art style must be designed fresh. Nobody on the team opens Lose Them to copy screens. A one-time reference viewing for genre only is fine, but no screenshots of it in the repo.
6. Also avoid the other references' marks: "Need for Speed", "Most Wanted", "Heat" in an NFS-style badge, "Burnout", "Takedown", "Forza", "Horizon", "Asphalt", "Hot Wheels", "Traffic Racer". Generic words like "heat level" in gameplay text are fine.
7. **Charlie Brown's Roundabout** is a real place name (from a former pub) and may be used as a location. Never use Peanuts imagery, characters or fonts. In store marketing, prefer "South Woodford" or "North Circular" as the headline place.
8. Name shortlist checks (T-004): App Store search (UK and US storefronts), Google Play, Steam, Roblox, UK IPO, EUIPO and USPTO in classes 9, 28 and 41, and a domain/social-handle check. Report exact and similar hits per name. Final clearance before launch: **ask a lawyer** or use the IPO's pre-application check.

## Age-law status check (2026-12-19)

My standing notes (Utah and Louisiana in force in 2026, Texas blocked) are **out of date**. Current status:
- **Texas SB 2420:** **in force** for new Texas Apple Accounts since 2026-06-04. The district court injunction (2025-12-23) was stayed by the Fifth Circuit (2026-05-28), and the Supreme Court declined to vacate the stay (2026-07-06). The merits appeal was argued 2026-08-04, and no decision was found as of mid-December 2026. Sources: https://www.scotusblog.com/2026/07/supreme-court-allows-texas-to-enforce-law-requiring-age-verification-and-parental-consent-on-app/ · https://www.recordinglaw.com/us-laws/age-verification-laws/app-store-age-verification-laws/ · Apple https://developer.apple.com/news/?id=2ezb6jhj
- **Utah SB 142:** delayed by HB 498 to **2027-05-06**. Private suits only (minor or parent), $1,000 per violation.
- **Louisiana HB 570:** delayed by HB 977 to **2027-07-01**. Attorney General enforcement.
- **California AB 1043 (Digital Age Assurance Act):** **2027-01-01**. OS-level age-bracket signal; apps that request it must act on it.
- **Alabama HB 161:** **2027-01-01** for new accounts.
- **Brazil ECA Digital:** in force 2026-03-17; sanctions from late 2026/2027.
- Australia, Brazil, Singapore adult-confirmation gating affects 18+ apps only. Not relevant if we stay at 9+/13+ and drop the wheel.

**What we must do:**
- Ship Declared Age Range support where eligible (no behaviour change beyond logging the band locally and keeping child treatment).
- Watch `ageRatingCode` via StoreKit, and use PermissionKit's Significant Change flow if the age rating or a significant feature changes after launch.
- Subscribe to the App Store Server Notification for consent revocation. Without our own server in v1, this needs a decision: see SECURITY.md R-05.
- Re-check all of this at every release audit.

## Smaller findings from this review

- `git log` (6 commits, all branches) scanned for keys, tokens, private keys, AdMob IDs and Google API keys: **none found**. `.gitignore` covers `.env*`, `*.p12`, `*.mobileprovision`, `.claude/settings.local.json`. `.mcp.json` is committed and holds no secrets. Keep AdMob app/unit IDs in a non-committed xcconfig: they are not secret, but they let others generate invalid traffic on our account.
- Leaderboards without our own server: App Attest assertions need a server to verify, so they are out of scope for v1 (£0, no servers). Use rule-based plausibility in `GameCore`: reject submission locally if the time is below the route's physical minimum or the run's input log fails replay checks. Accept that jailbroken devices can still submit fake scores (open risk R-06).
- Saves: Codable file with an HMAC/checksum and range checks on load. Coins change only through `GameCore` rules. The key in the binary is obfuscation only, which is acceptable for a single-player game with no tradeable value.
- StoreKit 2: grant only inside `.verified`; "Remove ads" from `Transaction.currentEntitlements`; handle `revocationDate`.
