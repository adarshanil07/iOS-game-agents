# T-049 Vehicle lamps proud of the body (art-audio)

Cause: lamp boxes were 0.02 m deep centred 0.01 m inside the body end, so the outer face lay exactly on the body end face.
Fix (Assets/Source/gen_assets.py lines 143-144): lamps are now 0.04 m deep centred on the body end, so the outer face is 0.02 m proud and the inner face is buried 0.02 m inside.

Regenerated: car_nippy, traffic_hatchback, traffic_saloon, traffic_van, traffic_lorry, traffic_bus. Generated all 20 models into scratch with Pillow 10.4.0 in build/venv (git-ignored); the other 14 usdz are text-identical to the committed ones (checked 4 of them by diff: van_speedcamera, camera_fixed_yellow, a sign, a fascia), so they were not replaced.
Compared old and new usda: only the Headlamps/Taillamps point z values changed; part names, materials and triangle counts are identical.
Length grows by 0.04 m per vehicle (e.g. nippy 3.90 -> 3.94 m); width and height unchanged.

Other coplanar faces found, NOT changed (out of this task's scope, producer to decide):
- Wheels on every vehicle (including van_speedcamera): outer face at x = W/2 equals the body side face, so wheel sides may flicker against the body side.
- van_speedcamera Stripe: width W equals body width, so its side faces sit on the body sides (and the stripe is 0.98 L long, ends 0.01 L inside). Likely flicker; the fix is to make it about 0.02 m wider.
- Cabin: width 0.92 W, ends inside the body length except traffic_van, whose cabin rear face is at L/2 but sits above the body, so no overlap. Cabin bottom equals body top but faces are opposed, so no flicker.
