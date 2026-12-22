# T-134 Buildings and facades (art-audio)

Generator: `python3 -I Assets/Source/buildings/gen_buildings.py <Resources/Buildings> <workdir> <sheet.png>` (Pillow, numpy, usdzip). Own geometry and drawing; wall bases are already-credited Poly Haven CC0 tiles (brick, render, cladding, roof_tile). No text, numbers or signage drawn anywhere (shopfront fascia band is deliberately blank; atlases checked by eye). Name audit count 0 on generator and manifest. All files pass `usdchecker` and load in RealityKit (spot-checked).

Conventions: Y up, 1 unit = 1 m, pivot at base centre, front face = +Z. Files flattened-unique: `bld_<type>_lod<N>.usdz`, `bld_roof_<kind>_lod<N>.usdz`, `bld_<type>_atlas.jpg`. Folder entry in manifest.json; per-file detail in Buildings/buildings_manifest.json.

| Type | Footprint WxD, height | LOD0 / LOD1 / LOD2 tris | Roof |
|---|---|---|---|
| semi | 10x8, 5.2 | 118 / 24 / 10 | roof_gabled (ridge along X) |
| terrace (3 houses) | 15x7, 5.3 | 144 / 32 / 10 | roof_gabled |
| retail shed | 30x20, 6.0 | 242 / 56 / 10 | flat, built in |
| industrial | 25x15, 8.0 | 210 / 48 / 10 | flat, built in |
| flats | 20x12, 12.0 | 360 / 72 / 10 | roof_hipped |
| roof_gabled / roof_hipped | 12x8, rise 2.6 (scale X, Y, Z to fit) | 10 / 6 / 6 and 6 / 6 / 6 | |

LOD0 is under the 200-600 target for semi and terrace (118, 144): the windows are painted, not modelled. Roofs overhang 0.35 m at LOD0 only. Gable mesh `gable_wall` is a separate material (plain salmon brick colour) that the world builder may rebind to atlas cell 15.

Atlas: 1024 px, 4x4 cells of 256 px, same layout in every set (list in buildings_manifest.json `_atlas`): 0 plain, 1 window, 2 window pair, 3 door, 4 large glazing, 5 roller door, 6 balcony, 7 stair window, 8 plinth, 9 trim stone, 10 plain B, 11 window with blind, 12 baked far front (LOD1/2), 13 baked far side, 14 flat roof, 15 gable end. A cell stands for one 2.5 x 2.6 m bay and is stretched to the real bay. The route builder can use the atlas directly to extrude OSM footprints (one quad per bay per storey, pick cells from codes) rather than the sample models. Cells are 0.4 percent inset against bleed; v is bottom-up (USD). Models have 1 mesh, 1 material (roofs 2).

Memory: texture per set 1024x1024 as ASTC 6x6 is about 0.62 MB with mips, so all 5 sets 3.1 MB, plus a 256 px roof tile about 0.05 MB; about 3.2 MB total (plain JPG decoded to RGBA8 would be about 5.3 MB per set, 27 MB, if not compressed: compress at build). Disk: Buildings folder 4.2 MB (atlas is embedded in each USDZ, so a copy per LOD; the loose JPG is for the route builder).
Tris for a typical scene tile is the engineer's budget: LOD2 is 10 tris per building.

Screens: docs/reports/screens/T-134-buildings.png (own software render, no PBR) and T-134-buildings-atlases.png. Not placed in the game (T-135). Security review (assets) pending.
