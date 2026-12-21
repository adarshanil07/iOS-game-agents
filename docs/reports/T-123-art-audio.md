# T-123 car models (owner: art-audio)

Generator: `python3 -I Assets/Source/cars/gen_cars.py <Resources dir> <workdir> <sheet.png>` (Pillow, numpy, `usdzip`). Own work, CC0 dedication, no third-party input, no real badges, grilles or likenesses. All 10 files pass `usdchecker` and load in RealityKit (checked: wheel_fl and wheel_rr found, lamp meshes have materials, extents match the sizes below).

| File | Where | Tris | L x W x H (m) | Default paint |
|---|---|---|---|---|
| car_nippy | Resources/ | 3324 | 3.95 x 1.75 x 1.50 | #C23B2E |
| car_saunter (new) | Resources/Vehicles/ | 3420 | 4.75 x 1.82 x 1.45 | #2E5FA3 |
| car_errand (new) | Resources/Vehicles/ | 3122 | 4.45 x 1.80 x 1.85 | #E3B23C |
| traffic_hatchback | Resources/ | 3420 | 4.10 x 1.78 x 1.48 | #C9CCD0 |
| traffic_saloon | Resources/ | 3420 | 4.80 x 1.83 x 1.45 | #E8E6E0 |
| traffic_estate (new) | Resources/Vehicles/ | 3228 | 4.90 x 1.83 x 1.50 | #8C9298 |
| traffic_van | Resources/ | 3266 | 5.25 x 1.95 x 2.20 | #F0EFEA |
| traffic_cab (new) | Resources/Vehicles/ | 3363 | 4.90 x 1.94 x 1.78 | #2A2B2E |
| traffic_lorry | Resources/ | 2512 | 10.04 x 2.54 x 3.80 | #C23B2E cab, #E8E6E0 box (paint2) |
| traffic_bus | Resources/ | 2644 | 10.86 x 2.55 x 4.40 (double-decker) | #C23B2E, cream band (paint2) |

Conventions: Y up, 1 unit = 1 m, origin at ground centre (tyre bottoms y=0), car faces -Z (VehicleSync moves along -Z at yaw 0), driver's left = -X. Nodes: `body` (meshes `paint`, `paint2`, `glass`, `trim`, `lamp_head`, `lamp_tail`, `lamp_indicator`, `lamp_sign`) and `wheel_fl/fr/rl/rr` (Xform at the wheel centre, spin about X; meshes `tyre`, `rim`, `trim`). Materials are named like the meshes; `paint` is clear-coat (roughness 0.25, clearcoat 1), `glass` roughness 0.05, `lamp_*` emissive. Colours are written as sRGB values as-is, the same convention as the T-027 placeholders. Texture: none (flat colours), so no texture memory. Files are 250 to 340 KB each (ASCII USD, about 3.1 MB for all 10).

## Wiring needed in GameWorld (not edited)
1. `SceneModels.vehicleAssets` (SceneModels.swift:15) lists only 6 names. Add `car_saunter`, `car_errand`, `traffic_estate`, `traffic_cab`. `.process` flattens folders, so `Entity(named: "car_saunter", in: WorldAssets.bundle)` works (names are unique).
2. `assetName(forTraffic:)`: map `estate` to `traffic_estate`, `blackCab` to `traffic_cab` (suv can keep `traffic_saloon`). `assetName(for: .player)`: map CarID saunter to `car_saunter`, errand to `car_errand`, others to `car_nippy`.
3. `MaterialMerge.merge` collapses everything into one mesh and one palette: wheel nodes (so no wheel spin), emissive (lamps become flat colour) and the clear-coat settings are lost. Fine for far traffic. For the player car and near traffic, skip the merge (about 8 draws each) or merge only the body and keep `wheel_*` as separate children. To recolour a car, edit the `paint` material before merging.
4. `makeVehicle` scales the template to the size box by extents (x width, y height, z length); the models already match the box, so the scale is about 1. The van is 5.25 x 1.95 x 2.20 and is scaled to `smallVan` (4.4 x 1.8 x 1.85) or `deliveryVan` (5.95 x 2.05 x 2.55), a stretch of 0.84 to 1.16; acceptable, or add a second van model later.

## Notes
- Contact sheet `docs/reports/screens/T-123-cars.png` is rendered by the generator's own flat-shaded software rasteriser (no PBR, no emissive glow, no reflections). Check the look in-game via the T-027 overlay once wired.
- Visible limits: wheel arches are cut as dark notches and the glasshouse is faceted; it reads as chunky arcade low-poly rather than smooth. If it still looks tacky, the next step is a smoothing pass (more stations) within the 4k cap, or a CC0 Kenney or Quaternius car kit; none was used.
- Triangle counts are all inside the 2k to 4k target; texture budget n/a; materials 8 to 9 per file before the merge (ART_STYLE says 1, which the merge provides).
- security-compliance: own work only, no third-party input; manifest and CREDITS rows updated (6 rows changed, 4 added, plus a `Vehicles` folder manifest entry). Existing manifest entries for the six legacy files now show real triangle counts and drop `placeholder`.
