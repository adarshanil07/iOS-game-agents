# Art direction: the M3.2 look pass (T-155)
owner: art-audio · status: draft for engineers · decision: docs/DECISIONS.md#D-P32 (addendum: "graphics look old")

Builds on `docs/ART_STYLE.md` (palette, budgets, texture rules: still valid) and sets the numbers and RealityKit features engineers use. Roads (lanes, markings, furniture) are specified in GDD §13 (designer, in progress) and GDD §12.4: this doc does not repeat them, it only says how roads are lit and shaded. Budget is £0: CC0 or procedural only. Nothing here is in `Assets/` yet; every download needs a CREDITS.md row and a security-compliance check first.

## 0. Why it looks old (diagnosis from the code, to be confirmed on device)
- One flat sun (40 deg, 2600 lux), one 1k HDR, a gradient sky dome and three translucent haze cylinders: no tone mapping, no bloom, no grade, so colours are flat and clipped (`Look/LookTuning.swift`, `HazeShells.swift`).
- Haze is shell geometry, not a per-pixel fog, so it cannot match sky and ground exactly, costs full-screen overdraw, and is off on Low.
- Buildings are boxes with facade atlases; roads are tiled textures with no wear variation; no post-processing at all (`feel.json` motionBlur is false).
- User-reported flicker in front of the car is probably one of: shadow cascade swimming or depth-bias acne on the automatic projection; coplanar road decals (markings, wheel-track strips) z-fighting; haze shells intersecting near geometry. Engineers must find the real cause first (separate task); section 1.3 lists the fixes to try in order.

## 1. Lighting
### 1.1 Sun (`DirectionalLightComponent`, entity `lookSun`)
| Preset | Elevation | Azimuth | Colour (sRGB) | Intensity | Use |
|---|---|---|---|---|---|
| Day (default) | 38 deg | -35 | #FFF1DC | 2800 | Most routes |
| Overcast | 55 deg | -35 | #E6ECF2 | 1600, shadows softer | Bad-weather events later |
| Golden hour | 12 deg | -60 | #FFC890 | 2400 | Hero screenshots, one late route |
Sun stays low enough to give long readable shadows on the road, never straight overhead. Keep the sun fixed relative to the world, not the camera, so shadows do not crawl as the car turns.

### 1.2 Image-based light (`ImageBasedLightComponent` plus `ImageBasedLightReceiverComponent` on the root)
- Use `EnvironmentResource` from a Poly Haven HDRI (CC0). Today: 1k `kloofendal_48d_partly_cloudy_puresky`. Target: 2k on High (about 12 MB resident), keep 1k on Low. Pair day with a partly cloudy sky, overcast with an overcast sky. The same HDRI is also the visible sky (section 3) so reflections on cars match what the player sees.
- IBL intensity exponent 0 today; target +0.3 on High so shadowed sides keep colour, tuned until asphalt in shade reads about #3E4044.

### 1.3 Shadows and flicker control
- Keep `DirectionalLightComponent.Shadow(shadowProjection: .automatic(maximumDistance:), depthBias:)`. High: 80 m, Low: 21 m (as now, but only the player car and the nearest 8 traffic cars cast; buildings do not cast on Low).
- Flicker checklist, apply in order and stop when it is gone: (1) raise `depthBias` from 2 in steps of 1 up to 5 only if acne shows; (2) make the camera near plane 0.3 m and far 900 m, not 0.01 / 5000, to keep depth precision; (3) lift every road decal 2 to 5 mm above the road mesh or put markings in the road texture, never coplanar; (4) switch the sun's light-space motion off by not rotating the sun at runtime; (5) turn off haze shells for one test run to rule them out; (6) if swimming remains on High, shrink max distance to 50 m: a tighter, steadier shadow beats a long unstable one.
- Cheap grounding for everything beyond the shadow distance: `GroundingShadowComponent` on traffic cars and props (already in ART_STYLE).
- Baked contact darkening: ambient-occlusion strips under barriers and building bases in the texture or vertex colour (procedural, free).

### 1.4 Time of day
Static per route in M3.2 (no cycle, so no shadow crawl and no extra cost). Each route names a preset from 1.1 in level data. A slow cycle is out of scope.

## 2. Materials (`PhysicallyBasedMaterial`, one shared material per surface kind)
### 2.1 Asphalt
- Existing CC0 sets are in CREDITS (Poly Haven asphalt_02, asphalt_04, road_damaged). Use three variants blended per 25 m chunk by vertex colour or by swapping material: fresh dark (#4A4C50, roughness 0.85), normal (#55575B, 0.80), worn/patched (#62646A, 0.75).
- Wheel-track darkening: a 1024x256 strip (multiply, 10 to 15 percent darker, roughness 0.7) down each lane at 0.9 m either side of the lane centre; this single detail does more for "a real road" than anything else on the surface.
- Wet variant (later weather, optional): same albedo darkened 25 percent, roughness 0.25, clearcoat 0.6 via `PhysicallyBasedMaterial.clearcoat`; relies on the HDRI for reflection. Do not ship a real puddle shader.
- Texture density: 1 tile = 4 m; use anisotropic-friendly mipmaps (generate mips, ASTC 6x6); on Low use the 512 px variant. Markings stay crisp at distance via the road texture's mip chain plus a thicker line in far mips (GDD §13 owns the marking geometry).

### 2.2 Buildings (so they are not flat boxes)
- Facade atlas (1024 px, exists) gets per-building variation: 4 tint variants (multiply base colour by #FFFFFF, #E8DCCB, #D9D3E0, #CFC2B4) chosen by hash of the OSM footprint id; 2 window-state variants (lit windows only at golden hour or dusk).
- Windows: separate emissive-free glass strip in the atlas with roughness 0.1, slightly darker and bluer than the wall (#5C6B7A), reflecting the HDRI. Recessed look comes from a baked AO band and a normal map, not geometry.
- Silhouette: a 0.4 m parapet or eave box and a pitched roof (exists as bld_roof_*) on every footprint; chimney and flat-roof plant box on a seeded 1 in 3. Height variation from OSM levels plus a seeded plus or minus 1 m.
- Distance LOD: beyond 250 m a plain box with the same atlas colour averaged (no window detail), faded into haze.
- Triangle budget unchanged (200 to 600 per building LOD0).

### 2.3 Car paint
- Body: `PhysicallyBasedMaterial` base colour saturated, metallic 0.6, roughness 0.3, clearcoat 1.0, clearcoatRoughness 0.05. Glass: dark #1A222B, roughness 0.05, opacity 0.8 only on the player car (traffic glass is opaque dark for cost). Tyres roughness 0.9, no metallic. Brake lights: emissive for bloom (section 4).
- Player car gets the reflection benefit of the same HDRI. Traffic stays palette-merged, 1 draw each.

### 2.4 Road furniture
Barriers metallic 0.8 roughness 0.45 with a faint streak texture; lighting columns metallic 0.5 roughness 0.5, dark grey #8C9298; signs keep Crown colours, retroreflective feel by raising sign-face emissive 0.15 (not lit-by-light, just to avoid dark signs in shade); kerbs get edge dirt from the existing kerb PBR set; grass verge from the existing Poly Haven set, with a second, larger-scale noise tint multiply (procedural) to break tiling.

## 3. Sky and haze
- Sky: show the HDRI itself as the visible sky (a large inverted sphere or `SkyboxComponent` equivalent is not available on iOS, so keep the dome mesh but texture it from the same HDRI at 2k on High) instead of the procedural gradient. Fall back to the gradient only if the HDRI fails to load (current behaviour).
- Haze: keep the horizon colour equal to the HDRI horizon sample, not a fixed #D5DCE2; haze start 250 m, full 700 m on High. Replace the 3 translucent shells with a per-pixel fog term in the shared material shader (a `CustomMaterial` surface shader) only if the build supports compiling Metal in the gate (today `xcrun metal` fails, see HazeShells.swift). Until then keep shells but cut to 2 on Low (not 0), because an empty-looking distance is the user's complaint. Pop-in of buildings is hidden by haze: fade-in building tiles by scaling from 0.98 to 1 is not needed, just keep far tiles inside the full-haze distance so they appear fully hazed.

## 4. Post-processing: native vs Metal
| Effect | Native RealityKit (iOS 26) | Needs Metal pass | Decision |
|---|---|---|---|
| Tone mapping and exposure | `ToneMappingComponent` (curve, exposure in stops) on the camera entity | no | Use. ACES-like curve, exposure +0.3 EV day, -0.2 EV golden hour. |
| Bloom | `BloomComponent` + `BloomOptionsComponent` (intensity, threshold, radius); prefer hierarchical scope on emissive objects. Needs Apple7 GPU or later. Apple warns of frame cost; a forum report says it lags behind the camera on iOS | no | High only: threshold high, scope hierarchical on brake lights, headlights, camera flash, sign emissives. If the lag shows on device, drop bloom and keep the emissive look. |
| Colour grade (warm, contrast 1.05, saturation 0.95) | No colour-grade component | yes: `PostProcessEffect` / `RealityViewPostProcessEffect` (iOS 26) with a Metal compute shader | Cheap approximation without Metal: bake the grade into material colours and the HDRI. Metal grade is phase 2. |
| Vignette | none | yes (same pass as grade) | Phase 2, subtle 8 percent. |
| Speed motion blur | none native | yes: radial blur in the post-process pass, strength from `feel.json` speedEffects, off with Reduce Motion | High only, phase 2, drop if over 1.5 ms. Speed lines already exist. |
| Anti-aliasing | RealityKit default MSAA | no | Leave as is. |
Metal caveat: `xcrun metal` fails in the current gate environment (see HazeShells.swift), so any `.metal` file cannot compile there. Phase 2 needs the architect to fix the shader toolchain or to accept a runtime-compiled `MTLLibrary(source:)` (security-compliance must agree). `RealityViewPostProcessEffect` details and a reported crash (FB25173230) on setting custom post-processing in a RealityView `make` closure must be checked in a spike before any commitment.

## 5. Per-tier cost table
Low = A15 / iPhone 13 baseline, High = A17 Pro and later. Frame budget 16.6 ms at 60 fps (Low may run 30 if the thermal downgrade fires).
| Feature | Low | High | Approx GPU cost High | Approx memory |
|---|---|---|---|---|
| Sun + shadows | 21 m, player + 8 cars, no building shadows | 80 m, player + 12 cars + near buildings | 1.5 to 2.5 ms | 8 to 16 MB |
| IBL HDRI | 1k | 2k | under 0.3 ms | 3 MB / 12 MB |
| Asphalt variants + wheel tracks | 512 px, 2 variants | 1024 px, 3 variants | under 0.2 ms | 4 MB / 12 MB |
| Building tint/window variants | tint only | tint + window glass | under 0.3 ms | none extra |
| Car clearcoat | on player only | on all | under 0.4 ms | none |
| Haze | 2 shells | 3 shells or per-pixel fog | 0.5 to 1.0 ms | none |
| Tone mapping | on | on | under 0.1 ms | none |
| Bloom | off | on (hierarchical) | 0.8 to 1.5 ms | 8 MB |
| Metal grade + vignette (phase 2) | off | on | 0.3 to 0.6 ms | 1 MB |
| Speed motion blur (phase 2) | off | on at speed | 0.6 to 1.0 ms | 8 MB |
All GPU figures are estimates; each phase must be measured on a device and logged in the T-155 follow-up task. Rule from ART_STYLE: an effect costing over 1.5 ms on an iPhone 13 class device is dropped. Total texture residency stays under 96 MB, draw calls under 150.

## 6. Ranked changes: biggest look gain for least work
| # | Change | Why it wins | Source and licence |
|---|---|---|---|
| 1 | Add `ToneMappingComponent` plus re-tuned sun (preset Day 2800 / #FFF1DC) and IBL +0.3: fixes flat, clipped colour in one small change | Native, no assets, one engineer-hour | None needed (own settings); sun values in 1.1 |
| 2 | Wheel-track strips and 3-way asphalt variation per 25 m chunk, markings in the road mip chain | Road is on screen 100 percent of the time | Poly Haven asphalt_02 / asphalt_04 / road_damaged, CC0 1.0, already in CREDITS; wheel-track strip procedural (own, CC0) |
| 3 | Better HDRI, matched to the sun, also painted as the visible sky, 2k on High | Reflections on cars and a believable horizon | Poly Haven HDRIs (CC0 1.0): `kloofendal_48d_partly_cloudy_puresky` (have 1k), candidates `overcast_soil_puresky`, `belfast_sunset_puresky` (verify the exact file ids on polyhaven.com before download) |
| 4 | Building variety: 4 tint variants, glass strips, eaves and chimneys, seeded heights | Removes the "boxes" look along the whole route | Kenney City Kit (Commercial / Suburban) for shape reference and optional roof and chimney meshes, CC0 1.0 (kenney.nl, verify the pack page); facade textures from ambientCG (CC0 1.0), pick sets such as brick and plaster in the Facade category (verify ids) |
| 5 | Shadow stabilisation (checklist 1.3) plus `GroundingShadowComponent` on traffic, and hierarchical bloom on lights (High) | Kills the reported flicker, adds sparkle on brake lights | None needed (procedural); bloom is native `BloomComponent` |
Phase 2 (after 1 to 5 are measured): Metal grade + vignette, then speed motion blur, then per-pixel fog.

## 7. References (described in words, no images copied)
1. Real A406 at dusk or on an overcast morning: a pale, milky sky almost the same colour as the road haze, dark tarmac with two lighter lines worn between the wheel tracks, red brick semis and pebbledash close to the verge, silver and white cars. Target mood for the Overcast preset.
2. A lorry-heavy dual carriageway on a bright day: hard, crisp shadows of lighting columns across all lanes, bright white lane lines, grey concrete barrier with a soft sheen on its top edge. Target for the Day preset and for line contrast.
3. Asphalt-style mobile racers (for example the Asphalt series): strong tone mapping, glossy clear-coated cars reflecting a visible sky, bloom only on lights and sparks, mild radial blur at speed. Target for car paint, bloom and the speed feel, but with calmer saturation than those games.
4. Real Racing 3 and similar sim-leaning mobile racers: wet road with sharp reflections after rain, fog-softened far distance hiding the draw limit. Target for the optional wet variant and for how haze hides pop-in.
5. Golden hour on a UK suburban main road: low orange sun, long shadows pointing along the road, windows catching light, near-black shadows softened by sky light. Target for the Golden hour preset and for store screenshots.
