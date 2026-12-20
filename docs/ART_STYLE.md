# Art style guide (M3 graphics pass)
owner: art-audio · task T-091 · 2026-12-20 · status: draft for producer approval
Budget GBP 0 (D-P18). Free, licence-cleared assets only. Nothing bought. No shop names, logos or real makes anywhere in assets.

## 0. Honest limits of this research
- Reference pages were read as text (title, author, licence, description). No photo is shipped or traced. A human or the next art task should open each URL once and fill the "what to copy" notes in section 1.
- Poly Haven and ambientCG facts (CC0, sizes, poly counts) were read from their live API/docs on 2026-12-20. Kenney and Quaternius licence lines come from the pack pages / OpenGameArt / itch.io listings; re-confirm on the pack page when it is downloaded and save a copy of the page text next to the CREDITS row.
- No Google Maps or Street View. Mapillary: only images whose licence page says CC BY-SA, record per image; none are used yet.

## 1. Reference of the real roads
Geometry already comes from OpenStreetMap (data/routes/r1s1.route.json). References tell us surface, furniture and mood.

### Reference sources (study only, CC BY-SA 2.0 unless noted)
| Ref | URL | Author | Used for |
|---|---|---|---|
| A406 near Harlesden, jammed dual carriageway | https://www.geograph.org.uk/photo/428462 | Danny Robinson | grey asphalt, steel barrier, concrete lamp/sign clutter, overcast light |
| A406 Neasden, 40 mph camera section | https://www.geograph.org.uk/photo/725291 | Nigel Cox | camera poles, lane layout, silver-heavy traffic, grey sky |
| A406 twin-bore tunnel, The Angel, Edmonton | https://www.geograph.org.uk/photo/1394470 | John Reeves | tunnel portal, cutting walls |
| A406 Angel Road, Edmonton | https://commons.wikimedia.org/wiki/File:Angel_Road_(North_Circular),_Edmonton_-_geograph.org.uk_-_2752212.jpg | see page | edge of road, shops, pavement |
| A406 from Argon Road, Edmonton | https://commons.wikimedia.org/wiki/File:The_North_Circular_from_Argon_Road,_Edmonton_-_geograph.org.uk_-_6754292.jpg | see page | industrial edge, fence lines |
| A406 at Upper Edmonton | https://commons.wikimedia.org/wiki/File:The_North_Circular_Road_at_Upper_Edmonton_-_geograph.org.uk_-_5347576.jpg | see page | mixed housing/retail |
| A406 Edmonton from Dysons Road | https://commons.wikimedia.org/wiki/File:North_Circular_Road,_Edmonton,_London_N18_from_Dysons_Road_-_geograph.org.uk_-_315906.jpg | see page | estate housing behind trees |
| A12 / A406 Redbridge Roundabout | https://commons.wikimedia.org/wiki/File:Redbridge_Roundabout,_viewed_from_the_A12_Eastern_Avenue_from_Wanstead_-_geograph.org.uk_-_1490648.jpg and .../File:A12_and_North_Circular_Roundabout_near_Redbridge_-_geograph.org.uk_-_3382650.jpg | see pages | route 2 start, grass islands, signals |
| Charlie Brown's naming/layout (text) | https://en.wikipedia.org/wiki/Charlie_Brown%27s_Roundabout | Wikipedia (CC BY-SA 4.0) | junction facts only |
| UK sign designs | https://www.gov.uk/traffic-sign-images | DfT, OGL v3.0 | already in CREDITS |
Gaps: no openly licensed Charlie Brown's photo, M11 J5 or A13 Beckton photo was found by search (Commons search returned nothing; Geograph's own search needs a browser). Next step for the art task: browse Geograph squares TQ4178 (Charlie Brown's), TQ4296 (M11 J5), TQ4381 (Beckton) by hand and add rows. Licence must read CC BY-SA 2.0 on the page.

### Look of the real roads (from the pages above plus general knowledge; verify in the photos)
- **Surface:** mid-to-dark grey asphalt, patched, darker wheel tracks, lighter aggregate edges; always slightly worn. Markings are white, with yellow only on kerbside restrictions; thermoplastic looks slightly raised and dirty. Red-route and box-junction yellow grids at junctions. Cat's-eyes are not needed.
- **Central reservation:** A406 is mostly a narrow concrete or steel safety-barrier strip, sometimes grass with steel tension barrier; M11 and A12 have a continuous steel W-beam barrier and a hard strip. Kerbs: pale grey concrete, 100 to 150 mm up, chamfered face.
- **Lighting columns:** galvanised grey steel, 10 to 12 m, single bracket arm over the carriageway, orange sodium glow at night (we run daytime first).
- **Signs and gantries:** white-on-blue (A road: green with white on primary routes, M11 blue) direction signs on poles or gantries at junction approaches; speed-limit roundels; yellow fixed cameras on poles. Already modelled as boxes; swap to real USDZ meshes.
- **Vegetation:** roadside grass verge, mixed deciduous trees (plane, sycamore, birch) 8 to 15 m, hedges, scrub on embankments, railway-side buddleia. Mostly mid green, desaturated by London light.
- **Buildings by stretch:** Woodford/Walthamstow: 1930s semi-detached brick housing with hipped tile roofs, red-brown brick, pebbledash; retail parks: low flat-roofed sheds with big plain fascias and car parks; Edmonton: industrial units, corrugated cladding, yards, 1960s-70s flats and low terraces; Redbridge/A12: terraces, tube station, mid-rise flats; Beckton (A13): wide dual carriageway, retail sheds, flat marshy land, DLR viaducts; M11: cuttings, embankments, noise barriers, trees.
- **Sky and light:** frequently overcast or hazy; soft shadows, low contrast, warm-grey haze in distance. A bright day with a pale blue sky is allowed but never saturated.

## 2. Target style
"Arcade-realistic, softly desaturated London day". Grounded materials and lighting like a mobile racing game; chunky and readable on a 6-inch screen; NOT toy-bright. The brief's chunky glossy cars stay (cars may be slightly more saturated than the world so they pop).

### Materials (PBR)
- Use `PhysicallyBasedMaterial` everywhere: base colour, roughness, normal, and AO baked in. Metallic only on cars, poles, barriers.
- Textures: JPG/PNG source to ASTC 6x6 (about 3.6 bits per pixel, via `xcrun texturetool`) at 512 or 1024 px, tiled, one material per surface kind, shared across all tiles. Max 2048 px per atlas (ARCHITECTURE section 12).
- Road: asphalt albedo + normal + roughness, UV in metres (1 tile = 4 m across), second UV or decal strips for markings; wet-look is off for v1.
- Fake detail: wheel-track darkening via a long 1024x256 strip decal down each lane, edge dirt on kerbs, skid marks later.
- Cars: palette-merged (T-027 MaterialMerge, 1 draw each) plus a clear-coat look (roughness 0.25 body, 0.05 glass) and a small baked-reflection cubemap.
### Lighting
- One `DirectionalLightComponent` sun (warm-white, soft angle about 40 degrees elevation) with `DirectionalLightComponent.Shadow` cascade limited to about 60 m around the player; shadows for the player car and nearest buildings only.
- Image-based lighting: one 1k or 2k HDR sky (`ImageBasedLightComponent`), plus the same HDR as the visible sky if a sky mesh is kept. Intensity tuned so the road reads mid-grey.
- Baked ambient occlusion in vertex colour or texture under cars, barriers and building bases; `GroundingShadowComponent` for traffic cars (cheap).
### Fog and distance
- RealityKit has no built-in scene fog. Use a `CustomMaterial` / ShaderGraph surface shader that blends colour toward the horizon haze colour by view distance, on the shared road/ground/building materials. Haze colour equals the sky horizon colour. Far plane stays 900 m; fade starts at about 250 m, full at 700 m. Hides pop-in and gives depth. Spike needed (see M3-A3).
### Post effects (verify in a spike on iOS 26; Architecture D-A01 says RealityView post-processing exists)
- Wanted: mild bloom on bright lights, speed-based radial blur or the existing speed lines, vignette, light colour grade (slightly warm, contrast 1.05). Any effect that costs more than 1.5 ms on an iPhone 13 class device is dropped. If RealityView offers no hook, do the grade through material colours and skip bloom.
### Colour palette (sRGB hex, approximate)
- Asphalt #55575B base, wheel track #46484C, kerb #B9B8B2, grass #6F8A55 (verge) / #7E9A62 (open), brick #8E5A45, render/pebbledash #CFC8B8, retail shed #D9D6CE and #7C8A99 cladding, roof tile #7A4B3A, steel barrier #A9AEB3, lighting column #8C9298, sign blue #0B4EA2 (sign faces keep Crown colours), sky zenith #8FB4DC, horizon haze #D5DCE2, sun warm #FFF1DC.
- Cars: saturated paints allowed (#C23B2E, #2E5FA3, #E3B23C, white, silver, black); silver and white dominate traffic as in the photos.

## 3. Sourced asset list (nothing downloaded yet)
All CC0 unless stated. "Pipeline" = how it becomes USDZ: glTF/FBX/OBJ into Reality Converter (user runs it) or `usdzconvert`/Blender CLI; textures re-encoded to ASTC.
| Need | Asset | URL | Licence | Size | Tris | Pipeline / notes |
|---|---|---|---|---|---|---|
| Road, patched | Poly Haven asphalt_02, asphalt_04, road_damaged | https://polyhaven.com/a/asphalt_02 | CC0 | 1k diffuse+normal+arm JPG about 3.4 MB (02), 2.4 MB (04) | n/a | Textures only; use at 1k then ASTC. Best candidate for lanes. |
| Road alt | ambientCG Asphalt* series | https://ambientcg.com/list?type=material&q=asphalt | CC0 | 1K-JPG zips about 5 to 15 MB | n/a | CC0 confirmed at https://docs.ambientcg.com/license |
| Pavement / kerb | Poly Haven concrete_pavement_02, herringbone_pavement_02 | https://polyhaven.com/a/concrete_pavement_02 | CC0 | about 2.8 MB at 1k | n/a | textures |
| Concrete wall / barrier face | concrete_wall_004 | https://polyhaven.com/a/concrete_wall_004 | CC0 | about 2.3 MB at 1k | n/a | |
| Brick facades | brick_wall_001 (1.0 MB), brick_wall_02 | https://polyhaven.com/a/brick_wall_001 | CC0 | 1k set 1 to 3 MB | n/a | tile 4 m; roof_tiles_14 (1.1 MB) for roofs |
| Industrial cladding | corrugated_iron | https://polyhaven.com/a/corrugated_iron | CC0 | about 1.9 MB at 1k | n/a | |
| Grass / ground | grass_path_2, aerial_grass_rock | https://polyhaven.com/a/grass_path_2 | CC0 | 1.7 and 2.4 MB at 1k | n/a | |
| Sky lighting | kloofendal_overcast_puresky, overcast_soil_puresky | https://polyhaven.com/a/kloofendal_overcast_puresky | CC0 | 1k HDR about 1.1 MB; 2k EXR about 17 MB | n/a | use 1k HDR for IBL; London-like soft sky |
| Sky (clear) | kloofendal_48d_partly_cloudy_puresky | https://polyhaven.com/a/kloofendal_48d_partly_cloudy_puresky | CC0 | 1k about 1.4 MB | n/a | |
| Road barrier | Poly Haven concrete_road_barrier_02 | https://polyhaven.com/a/concrete_road_barrier_02 | CC0 | glTF 1k about 2.9 MB | 42,578 (scan) | RISK for budget: must be decimated to under 300 tris (Blender decimate) or used as a texture reference only. |
| Lamp | Poly Haven street_lamp_01 / 02 | https://polyhaven.com/a/street_lamp_01 | CC0 | 1.8 to 2.1 MB | 30,610 / 20,338 | Same: decimate to under 400 tris; or build from our own box/cylinder mesh and use their texture. |
| Fence | modular_chainlink_fence | https://polyhaven.com/a/modular_chainlink_fence | CC0 | about 7 MB | 89,232 | Too heavy; use alpha-card plane with its texture instead. |
| Shrubs / trees | Poly Haven shrub_01..04, tree_small_02, island_tree_* | https://polyhaven.com/models | CC0 | 6.7 MB to 98 MB | 282k to 4.6M | NOT usable on phone as is. Use Quaternius trees below. |
| Cars / props kit | Kenney Car Kit (45 assets) | https://kenney.nl/assets/car-kit | CC0 | check on download | low poly (hundreds) | Style is toy-like; usable for hatch/van/bus proportions after repaint. Brief says fictional cars: keep unbranded. |
| Roads / city | Kenney City Kit (Roads, Suburban, Commercial) | https://kenney.nl/assets/category:3D | CC0 | each pack about 1 to 10 MB | low poly | Modular buildings with flat colours; good LOD far buildings. Check each pack page. |
| Nature | Quaternius Ultimate Nature Pack (150+ models) | https://quaternius.itch.io/150-lowpoly-nature-models | CC0 | 21 MB zip | low poly | Trees, bushes, grass; FBX/OBJ/glTF. Best tree source. |
| Street | Quaternius LowPoly Modular Street | https://quaternius.itch.io/lowpoly-modular-street | CC0 | check | low poly | street furniture and traffic |
| Buildings | Quaternius LowPoly Buildings pack | https://opengameart.org/content/lowpoly-buildings-pack | CC0 | check | low poly | OBJ/FBX, minimal textures |
| Sign poles etc. | Own meshes from gen_assets.py | in repo | CC0 | tiny | few hundred | keep own; OGL signs |
Licence risks (all must be recorded in CREDITS per file before use):
1. Poly Haven asks (not requires) for a link; we will credit anyway in the app credits screen. Their site terms do not apply to the CC0 files.
2. Third-party mirrors (OpenGameArt copies of Quaternius packs) can mislabel; download from the author's own page only.
3. Any pack containing real brand signage or real car shapes (some Kenney props) must be checked mesh-by-mesh by security-compliance; textures with logos are removed.
4. glTF files often embed an "extras" author field; keep it in a sidecar `NOTES.md`.
5. Do not use asset-store models, "free" Sketchfab models not marked CC0, or anything scraped from other games.
6. Geograph/Commons/Mapillary photos are CC BY-SA: study only, do not put in the app or textures.

## 4. Budgets (iPhone 13 class and newer; ARCHITECTURE section 12 holds the hard caps)
| Item | Target | Hard cap | Current (T-027) |
|---|---|---|---|
| Visible triangles | 150k | 400k | about 20k (whole scene 124k) |
| Draw calls | 100 | 150 | about 53 to 62 static + about 28 speed lines + vehicles |
| Active vehicles | 25 | 40 at 1 draw each | 1 draw each (merged) |
| Textures resident | 96 MB | 160 MB (total app 700 MB) | about 1 MB |
| Unique materials | 25 | 40 | about 10 |
| Car | 2k to 4k tris, 1 material, 512 px palette | 6k | 120 |
| Lamp / barrier / sign / tree | 300 / 200 per 10 m / 250 / 400 to 800 | | boxes |
| Building (LOD0) | 200 to 600 tris | | boxes |
| Shadow casters | player + 8 nearest | | none |
Rules: instance repeated props with `MeshInstancesComponent`; merge by 400 m tile and material (existing RouteGeometry); props beyond 250 m use a far LOD or are culled; 3 LODs for buildings (box with facade texture at far). Texture memory estimate: 12 tiled 1k ASTC 6x6 sets at about 0.9 MB (albedo) + 0.9 MB (normal) + 0.9 MB (ARM) with mips about 4 MB each = about 50 MB; plus a 1k HDR sky about 4 MB; plus car palettes. Frame budget: 16.6 ms, art may use 10 ms GPU. Measure each task with the T-027 overlay on an iPhone 13 class device (the user's phone via TestFlight until a device is attached); simulator numbers are not proof.

## 5. Proposed M3 tasks (max 3 in parallel, disjoint paths)
Group 1 (parallel, run first):
- **M3-A1 Materials and ground** · owner art-audio · paths `Assets/Source/materials/**`, `Packages/WorldAssets/Sources/WorldAssets/Resources/Textures/**`, `docs/CREDITS.md` (rows only for this task) · depends: T-091 approved · Acceptance: asphalt, kerb, pavement, grass, brick, render, roof, cladding textures converted to ASTC at 1k or lower with normal and ARM; markings atlas with edge wear; CREDITS row each; total texture memory under 60 MB (measured, listed); a manifest line per texture.
- **M3-A2 Props and street furniture** · owner art-audio · paths `Assets/Source/props/**`, `Packages/WorldAssets/Sources/WorldAssets/Resources/Props/**` · Acceptance: lighting column, W-beam barrier piece, concrete barrier piece, direction-sign pole and gantry, camera pole, 4 tree types, 3 hedge/shrub types, bin and bollard; each within section 4 tri caps, Y up, 1 m = 1 unit, pivot at base, USDZ, one material each; CREDITS rows; renders saved to `docs/reports/screens/`.
- **M3-A3 Lighting, sky and fog spike** · owner gameplay-engineer with art-audio review · paths `Packages/GameWorld/Sources/Look/**` (new), `Packages/GameWorld/Tests/LookTests/**`, `Packages/WorldAssets/Sources/WorldAssets/Resources/Sky/**` · Acceptance: sun + IBL + cascade shadow limited to 60 m, distance-haze shader on shared materials, optional bloom/grade spike with measured ms; frame time not worse than +2 ms on the T-027 overlay; screenshots at Charlie Brown's and mid-route; Look settings in `data/tuning/look.json` (designer-owned file: produce a proposal only).
Group 2 (after Group 1 merges):
- **M3-B1 Cars and traffic** · art-audio · paths `Assets/Source/cars/**`, `Packages/WorldAssets/.../Resources/Vehicles/**` · Acceptance: 3 player cars and 6 traffic types (hatch, saloon, estate, van, lorry, bus, cab) at 2k to 4k tris, clear-coat palette, wheels as separate nodes named `wheel_fl/fr/rl/rr`, lights emissive named `lamp_*`, fictional designs, security review passed.
- **M3-B2 Buildings and facades** · art-audio · paths `Assets/Source/buildings/**`, `Packages/WorldAssets/.../Resources/Buildings/**` · Acceptance: facade atlas sets for semi-detached brick housing, terrace, retail shed, industrial unit, flats; gabled/hipped roofs from OSM `roof:shape` hint kit; 3 LODs; no brand text.
- **M3-B3 Wiring (route builder uses the assets)** · gameplay-engineer · paths `Packages/GameWorld/Sources/World/**` (owned there) · Acceptance: placed props via instancing, textured road with UVs in metres, markings, kerb mesh; draw calls and triangles under section 4 targets; screenshots before/after.
Group 3: M3-C1 App icon and store screenshots refresh (art-audio, `Assets/icon/**`), M3-C2 audio pass (art-audio, `Packages/WorldAssets/.../Resources/Audio/**`; engine, tyre, wind loops from CC0 sources, positional vs flat marked).
Order note: A1 and A2 never touch the same paths; A3 touches only `GameWorld/Look`. B3 must not start until A1/A2 land. Every task goes to code-reviewer and security-compliance (assets).
