#!/usr/bin/env python3
"""Build the shipped material library from fetched Poly Haven files.

Usage: python3 -I build_materials.py <rawdir> <outdir>   (needs Pillow)
Inputs: <rawdir>/<name>_{albedo,normal,arm}.jpg (from fetch_polyhaven.py), polyhaven.lock.json, materials_meta.json.
Outputs in <outdir>: <name>_albedo.jpg, <name>_normal.jpg (copied unchanged), <name>_ao.jpg, <name>_roughness.jpg,
and <name>_metallic.jpg only when the set is metallic (metallicScale > 0); plus materials_manifest.json.
RealityKit PhysicallyBasedMaterial reads one channel per slot without swizzling, so ARM is split offline
into single-channel greyscale JPEGs. Metallic is dropped for non-metal sets (set metallic scale to 0 instead)."""
import json, os, shutil, sys
from pathlib import Path
from PIL import Image, ImageChops, ImageStat

HERE = Path(__file__).resolve().parent
QUALITY = 90

def seam_ratio(img):
    """Wrap-around edge difference divided by typical neighbouring-column difference; about 1 or less means it tiles."""
    g = img.convert("L"); w, h = g.size
    def d(a, b): return ImageStat.Stat(ImageChops.difference(a, b)).mean[0]
    col = lambda x: g.crop((x, 0, x + 1, h)); row = lambda y: g.crop((0, y, w, y + 1))
    edge = max(d(col(0), col(w - 1)), d(row(0), row(h - 1)))
    inner = max(d(col(w // 2), col(w // 2 + 1)), d(row(h // 2), row(h // 2 + 1)), 0.5)
    return edge / inner

def main(raw, out):
    raw, out = Path(raw), Path(out)
    lock = json.load(open(HERE / "polyhaven.lock.json")); meta = json.load(open(HERE / "materials_meta.json"))
    if out.exists():
        for f in out.glob("mat_*.jpg"): f.unlink()
    out.mkdir(parents=True, exist_ok=True)
    mats, total = [], 0
    for s in lock["sets"]:
        n = s["name"]; m = meta["sets"][n]
        shutil.copyfile(raw / f"{n}_albedo.jpg", out / f"{n}_albedo.jpg")
        shutil.copyfile(raw / f"{n}_normal.jpg", out / f"{n}_normal.jpg")
        with Image.open(raw / f"{n}_arm.jpg") as arm:
            arm = arm.convert("RGB"); ao, rough, metal = arm.split()
        ao.save(out / f"{n}_ao.jpg", quality=QUALITY); rough.save(out / f"{n}_roughness.jpg", quality=QUALITY)
        files = {"albedo": f"{n}_albedo.jpg", "normal": f"{n}_normal.jpg", "ao": f"{n}_ao.jpg", "roughness": f"{n}_roughness.jpg"}
        mean_metal = ImageStat.Stat(metal).mean[0] / 255
        if m["metallicScale"] > 0:
            metal.save(out / f"{n}_metallic.jpg", quality=QUALITY); files["metallic"] = f"{n}_metallic.jpg"
        elif mean_metal > 0.05:
            sys.exit(f"{n}: ARM blue averages {mean_metal:.2f} but metallicScale is 0")
        with Image.open(raw / f"{n}_albedo.jpg") as a:
            ratio = seam_ratio(a); size = a.size[0]
        total += sum((out / f).stat().st_size for f in files.values())
        mats.append({"material": n, "files": files, "sizePx": size, "tileMetres": m["tileMetres"],
            "tilesSeamlessly": ratio < 1.6, "seamRatio": round(ratio, 2),
            "suggestedTintSRGB": m["suggestedTintSRGB"], "intendedUse": m["intendedUse"], "usageNote": m["usageNote"],
            "metallicScale": m["metallicScale"], "meanMetallicInSource": round(mean_metal, 3), "priority": m["priority"], "zone": m["zone"],
            "source": s["page"], "author": ", ".join(s["authors"].keys()) if isinstance(s["authors"], dict) else str(s["authors"]),
            "licence": s["licence"], "upstreamFiles": {k: {"url": v["url"], "md5": v["md5"]} for k, v in s["files"].items()}})
    manifest = {**meta["header"],
        "_format": "Colour semantics: albedo is sRGB (load with .color semantic); normal, ao, roughness and metallic are raw/linear data (load with .normal / .raw semantic). normal = OpenGL (+Y up) tangent-space. ao, roughness, metallic are single-channel greyscale JPEGs split offline from the Poly Haven ARM map (R=AO, G=roughness, B=metallic) because RealityKit PhysicallyBasedMaterial samples one channel per slot without swizzling. A set has no metallic file when metallicScale is 0: set PhysicallyBasedMaterial.metallic to a constant 0.",
        "_tint": "suggestedTintSRGB is the sRGB (gamma-encoded, 0..1) colour matching the hex in docs/ART_STYLE.md; it is NOT linear. Convert with the platform colour API (UIColor sRGB) before multiplying.",
        "_memory": "Budget under 60 MB for the whole library. The loader must load sets per zone (priority 1 sets first; zone = road | roadside | buildings) and per LOD, and release sets no longer in view or in the next zone. Decoded footprint is about 5.3 MB per set (1k RGBA8 with mips, x5 maps) before GPU compression; ASTC conversion (about 6x smaller) is a follow-up once texturetool for iphoneos is available.",
        "_encoding": "1024x1024 JPG source, tiling. RealityKit TextureResource compresses at load. Offline ASTC: `xcrun --sdk iphoneos texturetool -e ASTC --bitrate 3.56 -f KTX -o out.ktx in.png` (not available on this Mac yet). Regenerate with Assets/Source/materials/fetch_polyhaven.py then build_materials.py (see their headers).",
        "_tiling": "tilesSeamlessly is measured by build_materials.py (wrap-around edge difference vs interior); seamRatio is that measure (lower is better). Repetition can still show on strong patterns; see usageNote.",
        "materials": mats, "parametric": meta["parametric"], "totalTextureBytes": total}
    with open(out / "materials_manifest.json.tmp", "w") as fh:
        json.dump(manifest, fh, indent=2); fh.write("\n")
    os.replace(out / "materials_manifest.json.tmp", out / "materials_manifest.json")
    print(f"total {total/1e6:.1f} MB")

main(*sys.argv[1:3]) if len(sys.argv) == 3 else sys.exit(__doc__)
