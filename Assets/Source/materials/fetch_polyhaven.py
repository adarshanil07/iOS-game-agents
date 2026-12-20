#!/usr/bin/env python3
"""Fetch 1k JPG PBR sets (diffuse, GL normal, ARM) from Poly Haven (CC0). Usage: fetch_polyhaven.py <outdir> <polyhaven_id>:<our_name> ...
Writes <our_name>_albedo.jpg, _normal.jpg, _arm.jpg (ARM = AO red, roughness green, metallic blue). Also stores author info."""
import json, sys, urllib.request, os
UA = {"User-Agent": "asset-fetch"}
import subprocess
def get(url):  # curl uses the macOS trust store (python.org builds often lack CA certs)
    return subprocess.run(["curl", "-sfL", "-m", "120", "-A", UA["User-Agent"], url], check=True, capture_output=True).stdout
out = sys.argv[1]; os.makedirs(out, exist_ok=True)
for spec in sys.argv[2:]:
    pid, name = spec.split(":")
    files = json.loads(get(f"https://api.polyhaven.com/files/{pid}"))
    info = json.loads(get(f"https://api.polyhaven.com/info/{pid}"))
    for key, suffix in (("Diffuse", "albedo"), ("nor_gl", "normal"), ("arm", "arm")):
        url = files[key]["1k"]["jpg"]["url"]
        open(f"{out}/{name}_{suffix}.jpg", "wb").write(get(url))
    print(json.dumps({"name": name, "id": pid, "authors": info.get("authors"), "url": f"https://polyhaven.com/a/{pid}"}))
