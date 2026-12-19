# T-030 slice art: security and compliance review
owner: security-compliance · date: 2026-12-19 · branch: worktree-agent-a4c1c44728ffddfb7 (ac9f610)

**Verdict: changes-requested (3 must, 4 should).** The licences are clean: everything is our own procedural work and nothing comes from a third party except the bundled Pillow font (see M2). The blockers are one invented sign in official style (rule 6), one undeclared font (rule 2 and rule 17), and attribution text that does not match rule 5 exactly.

## What was checked

- All 24 files in `Packages/WorldAssets/Sources/WorldAssets/Resources/`: 20 .usdz and 4 .png (the brief said 21 .usdz, but 20 is correct). Each one has a manifest entry and a CREDITS row, with nothing missing and nothing extra.
- Unzipped every .usdz. The 13 models are geometry only (no textures, no text). The 7 sign packages each hold one `*_face.png`, and I viewed every one. I also viewed the 4 loose PNGs.
- Searched the package strings for brand, police, TfL and operator names: no hits.
- Read the generator `docs/reports/T-030-gen_assets.py` end to end. It makes no downloads and reads no third-party files. Its only outside input is `ImageFont.load_default(size=…)`.

## Checklist

| Item | Result |
|---|---|
| Every asset in CREDITS with licence, commercial use and attribution | pass (24/24), except the font (M2) |
| Allowed licences only (rule 1) | pass: own work under CC0, plus the OGL statement for signs |
| Cars: no real make, shape, badge, grille or plate (rule 12) | pass: plain boxes with no grille, badge or plate; flat colours |
| Bus, van and lorry liveries (rule 14) | pass: the red bus is a plain box with no roundel, no "London Buses" and no Routemaster glazing |
| Shop fascias: no names, logos or text (rules 9–11) | pass: 5 plain colour slabs with blank panels. The per-shop checklist (11a) applies when real shops are mapped to them |
| Camera van livery (D-P08, T-020/T-021 report §3 condition 4) | pass: white body, plain yellow side band and yellow rear housing; no text, crest, partnership name, Met or TfL mark, Battenburg or chequer |
| Fixed camera | pass: generic yellow housing on a pole with no maker name |
| Speed limit roundels 20–60 (rule 6) | pass for meaning; numeral typeface is placeholder (S1) |
| National limit sign (rule 6) | **fail (M1b)**: black outer ring and thin bar |
| Camera-ahead sign (rule 6) | **fail (M1a)**: invented sign in official style |
| No crests, Royal Arms, roundel or Johnston (rule 7) | pass |
| Fonts recorded (rules 2, 17) | **fail (M2)** |
| Crown copyright / OGL v3.0 line (rule 5) | **fail (M3)**: uses `(c)` and not `©` |
| OSM / ODbL row | gap. No OSM data in this diff, but the row is needed before any `data/routes/*.route.json` ships (wording below) |
| Real-name leakage (rule 11b) | pass: no shop names in the assets |

## Must

**M1a. `sign_camera_ahead` is an invented sign in official style (rule 6).** The face is a red-bordered warning triangle with a camera inside and a "CAMERA" text plate below. The UK has no such sign. The real speed-camera sign (TSRGD diagram 878, often with the limit roundel above it) is a white rectangular plate with a black camera symbol, no triangle and no text. Fix it in `sign_png()` `kind=='camera_ahead'` in one of two ways:
- Redraw diagram 878: white rectangle, black camera pictogram in the real proportions, no red, no words.
- Rasterise the gov.uk traffic-signs image for diagram 878 (OGL v3.0, already credited).
In either case, record the diagram number in the manifest `source` and the CREDITS "Source link" column (for example `TSRGD 2016 diagram 878, gov.uk traffic sign images`; art-audio confirms the diagram number against the gov.uk image before committing).

**M1b. `sign_national_limit` is not accurate (rule 6).** Diagram 671 is a white disc with no black outer ring and a broad black diagonal band running from top right to bottom left. The draft has an 8 px black ring and a 14 px line. Fix: drop `outline`/`width=8` from the ellipse and draw the band as a filled polygon about 1/5 of the disc diameter wide, clipped to the disc. A pale grey rim is acceptable for contrast against white skies if needed. Also record the diagram number as in M1a.

**M2. Undeclared font (rules 2 and 17).** With Pillow 10.4.0 and FreeType, `ImageFont.load_default(size=…)` loads **Aileron Regular** (Sora Sagano / Dot Colon, CC0 1.0). It is rasterised into all 6 sign faces that carry text or numerals. CC0 is allowed, but every font needs a CREDITS row and the generator should not depend on whatever font Pillow happens to bundle. Fix:
- Add a CREDITS row: `| Aileron Regular (rasterised into sign_*_face.png; not embedded as a font file) | https://dotcolon.net/font/aileron/ (via Pillow 10.4.0 ImageFont.load_default) | Sora Sagano (Dot Colon) | CC0 1.0 | yes | None required |`
- In the generator, load the font by explicit path or pin Pillow (`# requires Pillow==10.4.0`), so a rerun cannot silently switch fonts.

**M3. The OGL attribution string must match rule 5 exactly.** CREDITS rows 14–20 and the manifest sign `licence` use `(c)`. The credits screen copies this text, so it must read:
`Traffic sign images © Crown copyright. Contains public sector information licensed under the Open Government Licence v3.0.`
Replace `(c)` with `©` in `docs/CREDITS.md` (7 rows) and in `manifest.json` (7 entries).

## Should

- **S1. Sign numerals.** Real roundels use Transport Heavy. Aileron is fine for the placeholder, but final sign art needs Transport (R-08 licence check first) or gov.uk sign images that already contain the lettering. Do not use a lookalike font of unknown licence.
- **S2. Move the generator out of `docs/reports/`** (see below).
- **S3. The van comment** says "yellow-and-black housing" but the model is yellow only. Keep it that way, or if markings are added later, use our own layout. No Battenburg yellow/blue or yellow/green, which is what real UK police and safety-camera vans use, and no "Safety Camera Partnership" style text (condition 4). If the van must read as "clearly marked" (D-P08), use generic text such as "SPEED CHECK" in our own font, and send it back to me before merge.
- **S4. Fascia colours are generic category colours.** When a fascia is tied to a real shop (rule 11a), I check the hue shift per shop. The petrol yellow and supermarket green are fine as unattached placeholders.

## OpenStreetMap (ODbL) row: exact wording

The OSMF attribution guidelines require the attribution to name "OpenStreetMap" and make clear the data is under ODbL, with a link to openstreetmap.org/copyright. In games, the attribution may go on a splash screen or credits page, and if the splash text cannot be clicked, the link must sit somewhere easy to find, such as "Data licences". That matches rule 5. Add this row to `docs/CREDITS.md` (art-audio owns the file; the map-data task should supply the extract date) before the first `data/routes/*.route.json` is bundled:

```
| OpenStreetMap map data: road geometry, lanes, speed limits, signals, camera nodes, building footprints, processed by tools/MapPipeline into data/routes/*.route.json (Derivative Database; the game is a Produced Work) | https://www.openstreetmap.org/copyright · Overpass API extract, <YYYY-MM-DD> per section | OpenStreetMap contributors | Open Database License (ODbL) 1.0, https://opendatacommons.org/licenses/odbl/1-0/ | yes (attribution; derivative database offered on request with extract, pipeline and patches, ODbL 4.6) | Map data © OpenStreetMap contributors (ODbL), openstreetmap.org/copyright |
```

The attribution text must be exactly the rule 5 string. Note for the architect: `docs/ARCHITECTURE.md:178` quotes "© OpenStreetMap contributors, ODbL". `Provenance.attributions` must emit the rule 5 string verbatim, not that shorter form.

## Generator script location

It may **not** stay in `docs/reports/`. Reports are throwaway task output, yet CREDITS and the manifest cite the script as the provenance of 24 shipped assets, so it must live in a durable, owned source path. Move it to `Assets/Source/gen_assets.py` (art-audio owns `Assets/`; it is outside every SwiftPM target, so it is never bundled). Then update:
- the 24 CREDITS "Source link" cells and the 24 manifest `licence`/`source` strings to the new path;
- the run line in the report.

Add a header comment with the Pillow pin (M2) and the `usdzip` requirement. It holds no secrets and makes no network calls, so it is fine to keep in the public repo.

## Risks for the user

None new. All T-030 art is our own work under CC0, apart from the Crown copyright sign designs under OGL. After M1–M3 the art set carries no trademark or copyright exposure. Real vehicle, shop and police designs come later and each needs its own review (rules 11a, 12, 15).

Sources: [OSMF attribution guidelines](https://osmfoundation.org/wiki/Licence/Attribution_Guidelines), [Pillow ImageFont docs](https://pillow.readthedocs.io/en/latest/reference/ImageFont.html), [Aileron licence (Font Squirrel)](https://www.fontsquirrel.com/license/aileron).

## Re-check after fix round 1 (2026-12-19, commit df063b4)

**Verdict: approve (0 must, 3 should).** I checked the text diff `build/review/T-030.diff` and the worktree. I unzipped `sign_camera_ahead.usdz` and `sign_national_limit.usdz` and viewed both faces, with the national-limit face composited onto a coloured background so the disc edge shows.

| Item | Result |
|---|---|
| M1a camera-ahead → diagram 878 | **pass.** White rectangular plate with a black camera pictogram and a white lens ring. No triangle, no red, no text. The usda references only `sign_camera_ahead_face.png`, and the quad is 0.9 × 0.9 m. Diagram number is in the manifest `source` and the CREDITS source link. |
| M1b national limit → diagram 671 | **pass.** White disc with no outer ring and a solid black band running top right to bottom left, about 1/5 of the diameter wide and clipped to the disc. Diagram number is recorded. |
| M2 font | **pass.** The Aileron Regular row matches the wording I asked for. The generator header documents the pin, and `assert PIL.__version__=='10.4.0'` stops a rerun under a different Pillow. Pinning the version instead of a font path is **acceptable**: `load_default(size=…)` reads font data embedded in Pillow, so there is no file path to pin, and the assert makes a silent switch impossible. Only the 5 speed roundels now carry glyphs (numerals); the camera plate has none. |
| M3 OGL string | **pass.** No `(c)` remains in CREDITS or the manifest. All 7 sign rows and entries carry the exact rule 5 string with `©`. |
| OSM / ODbL row | **pass**, with the `<YYYY-MM-DD>` placeholder **acceptable for now**: this diff bundles no `data/routes/*.route.json`, so there is nothing yet to date. Condition: the map-data task must replace the placeholder with the real extract date(s) in the same change that first bundles a route file. I will fail that change review, and any release audit, while the placeholder is still there. |
| Generator move | **pass.** The generator is now at `Assets/Source/gen_assets.py`, and nothing is left at `docs/reports/T-030-gen_assets.py`. All 24 CREDITS source cells and manifest strings point to the new path, and the header has the Pillow, `usdzip` and no-network notes. |
| Asset/manifest/CREDITS parity | pass: 24 assets plus manifest.json, and every asset has one manifest entry and one CREDITS row. |

### Should (non-blocking)

- **S5. FreeType fallback.** Line 202 (`except Exception: font=ImageFont.load_default()`) would fall back silently to Pillow's bitmap font if FreeType were missing, and that font is not in CREDITS. Replace the try/except with `from PIL import features; assert features.check('freetype2')` and call `load_default(size=150)` directly.
- **S3 still open.** The comment at `Assets/Source/gen_assets.py:165` still says "yellow-and-black rear camera housing", but the model is yellow only. Fix the comment so nobody later "restores" a marking pattern from it.
- **Report nit.** `docs/reports/T-030-art-audio.md:3` says 21 models; there are 20.

S1 (Transport typeface before final art) and S4 (per-shop fascia hue check) carry forward unchanged.

### Risks for the user

None new. The two sign faces now match real UK designs (diagrams 878 and 671) and use no invented official-looking signage. The only open legal item is the OSM extract date, which applies only once map data ships.
