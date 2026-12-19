# T-030 Slice art (art-audio)

All 20 models and 4 textures are procedural placeholders made by `Assets/Source/gen_assets.py` (Python + Pillow, run `python3 -I gen_assets.py <outdir> <workdir>`; needs macOS `usdzip`). No third-party files, no downloads. Total about 240 KB.

Conventions: metres, Y up, forward = -Z, pivot at the ground centre of the footprint (signs and cameras: pole base). Bounding boxes: Nippy matches `cars.json` (1.75 x 1.5 x 3.9); each traffic model fits inside its `traffic.json` sizesMetres box (hatchback 4.0 x 1.76 x 1.47, saloon 4.7 x 1.82 x 1.45, van 4.4 x 1.8 x 1.85, lorry 9.0 x 2.5 x 3.6, bus 10.8 x 2.55 x 4.4). Manifest boxes are the real mesh extents. Triangles: 120 per car or lorry or bus, 96 camera van, 48 fixed camera, 14 per sign, 24 per fascia (about 1,080 for the whole set). Materials are flat-colour UsdPreviewSurface, 5 per vehicle, 2 per sign. All files pass `usdchecker`.

Traffic mapping (`traffic.json: mix`): hatchback, saloon, van, lorry, bus have models. estate, suv, smallVan, deliveryVan, blackCab reuse saloon or van with a non-uniform scale until real art exists (engineers: scale by the `cars.json` box). Mobile camera van (D-P08): `van_speedcamera.usdz`, plain white, unbranded, yellow rear camera housing (roof housing makes it 2.54 m tall).

Signs: speed 20/30/40/50/60, camera-ahead plate, national-limit end. Fascias: 5 unbranded colour slabs (supermarket, petrol, takeaway, food, generic), no text or logo. Textures use a 256 px noise PNG (road), 128 px (kerb), two marking strips.

Not done: sounds (not in T-030's list); final artwork; animations (none needed). Sign faces carry the OGL Crown copyright line, to go on the credits screen. No real marks anywhere.

## Fix round 1
Signs: camera-ahead redrawn as TSRGD diagram 878 (no text); national limit as diagram 671 (no ring, 1/5 band). Font Aileron declared; generator asserts Pillow 10.4.0. "(c)" replaced by "©". OSM ODbL row added. Generator moved to Assets/Source/gen_assets.py.
