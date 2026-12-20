# T-106 security/licence review: PBR material library
owner: security-compliance · reviewed: worktree-agent-a13437562602acf0c @ 67b925f · 2026-12-20

**Verdict: approve. 0 must-fix items. 1 follow-up that blocks the next TestFlight run, plus 2 recommended changes.**

## What was checked

| Check | Result |
|---|---|
| Licence | pass. polyhaven.com/license (fetched 2026-12-20): all assets are CC0, commercial use allowed, credit is appreciated but not required. |
| IDs and authors | pass. All 11 IDs resolve on api.polyhaven.com as textures (type 1). The authors and roles in materials_manifest.json and CREDITS.md exactly match the API for asphalt_02, asphalt_04, road_damaged, concrete_wall_004, concrete_pavement, grass_path_2, corrugated_iron, brick_wall_001, rough_plaster_03, roof_tiles_14 and corrugated_iron_02. |
| Files match the source | pass. The MD5 of every one of the 33 bundled JPGs matches the MD5 Poly Haven publishes for that ID, map and 1k JPG. The files are unmodified originals. 11 x 3 maps, all 1024 px. |
| CREDITS.md rows | pass. 11 rows, each with files, URL, author, licence, commercial use and attribution. manifest.json adds a folder entry that points to them. |
| Trade dress, brands, text | pass. I looked at all 11 albedos: plain asphalt, concrete, brick, render, tiles, corrugated metal and grass. No logos, lettering, shop names or signage. |
| Embedded metadata | pass. No GPS, camera or authoring-tool fields. The audit found 0 hits on the JPEG APPn/COM segments alone (4.4 KB across 33 files). |
| Fetch script | pass with notes. Only api.polyhaven.com is hard-coded. It is a dev tool in Assets/Source and is not in the app bundle. |
| Secrets | pass. No keys or tokens in the diff. |

## Name-audit hits: false positives, accepted
- Running map-pipeline audit on Resources/Materials gives 42 hit lines, all in .jpg files: entry #11 x32, #13 x4, #20 x3, #6 x2, #29 x1. materials_manifest.json has 0 hits.
- The same audit run on only the metadata segments of the same 33 files gives **0 hits**. So every hit is inside Huffman-coded pixel data. That is chance: the entries are 2 to 4 characters long, the data is about 23 MB, and the match is case-insensitive.
- Text in a texture can only show up as visible pixels, and I checked those by eye. The hits are acceptable.
- **The audit should not scan compressed image data.** As written, `scripts/testflight.sh` (lines 216-224) accepts only entry 10 and 11 hits in the binary, Assets.car and `.png` files. The next TestFlight verify will therefore **fail** on these .jpg hits.

## Follow-up (blocks the next TestFlight run, not T-106; the producer assigns the owner of tools/MapPipeline and scripts/)
F1. In `tools/MapPipeline/Sources/MapPipelineCore/Audit.swift`, scan image files by format, not as raw bytes:
- JPEG: scan APPn and COM segments up to SOS.
- PNG: scan the tEXt, iTXt and zTXt chunks, inflating zTXt.
- KTX/ASTC: scan the key/value metadata only.
Add a test that a JPEG with a banned name in a COM segment is still flagged. Then remove the `.png` clause from the entry-11 allowlist in testflight.sh, keeping the anchored allowlist for the binary and Assets.car. Do not widen the allowlist to `*.jpg` by entry number: that would hide a real name in JPEG metadata.

## Should (art-audio)
S1. Pin what the fetch script downloads:
- Reject any download URL whose host is not `dl.polyhaven.org`.
- Check each file against the `md5` that the files API returns.
- Write the MD5s into materials_manifest.json (a `md5` per file), so a later re-fetch is reproducible and can be checked.

S2. Poly Haven asks for a courtesy credit. When the credits screen exists, add one line: "Textures: Poly Haven (polyhaven.com), CC0". It is not legally required. Track it with the OSM attribution line, which **is** required.

## Risks for user
None material. CC0 waives copyright, and the textures show no third-party marks. CC0 does not grant trademark or publicity rights, which is why the brand check by eye matters for future additions too.
