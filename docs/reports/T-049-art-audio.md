# T-049 Vehicle lamps proud of the body (art-audio)

Cause: lamp boxes were 0.02 m deep centred 0.01 m inside the body end, so the outer face lay exactly on the body end face.
Fix (Assets/Source/gen_assets.py lines 143-144): lamps are now 0.04 m deep centred on the body end, so the outer face is 0.02 m proud and the inner face is buried 0.02 m inside.

Regenerated: car_nippy, traffic_hatchback, traffic_saloon, traffic_van, traffic_lorry, traffic_bus. Generated all 20 models into scratch with Pillow 10.4.0 in build/venv (git-ignored); the other 14 usdz are text-identical to the committed ones (checked 4 of them by diff: van_speedcamera, camera_fixed_yellow, a sign, a fascia), so they were not replaced.
Compared old and new usda: only the Headlamps/Taillamps point z values changed; part names, materials and triangle counts are identical.
Length grows by 0.04 m per vehicle (e.g. nippy 3.90 -> 3.94 m); width and height unchanged.

## Part 2: wheels and speed-camera stripe (producer widened scope)

- Wheels (all 7 vehicles incl. van_speedcamera): centre x moved from W/2-0.12 to W/2-0.14, so the outer face is 0.02 m inside the body side (inner face 0.26 m in). Only wheel x values changed (32 points per model); y/z unchanged. Wheels still show below the body (body bottom is 0.05 m above wheel centre height minus half wheel... i.e. at y = wheel radius - 0.05, wheels reach y = 0) from side and rear.
- van_speedcamera Stripe: width W+0.02, so each side face is 0.01 m proud of the body side (8 points changed, x only).
- Regenerated with build/venv Pillow 10.4.0 into scratch; replaced the 6 vehicles + van_speedcamera usdz. Old vs new usda: same part names, materials and triangle counts; only Wheels (and Stripe on the van) points moved, x only. Overall width unchanged (the van stripe now spans W+0.02 = 2.02 m).
- Throwaway pairwise check (all axis-aligned face planes of parts on different meshes, equal within 1e-4 m with positive overlap area) over all 20 models: vehicles and van now have only Body top / Cabin bottom, which are opposed faces (cabin sits on the body, hidden contact, no z-fight). Before: 5 per vehicle (wheels x4, ... ) and 7 on the van. Fascia Slab/Panel front also touch as opposed faces (panel sits on slab), not changed.
- Render: Quick Look thumbnail gave no output; no render or simulator view was made.
