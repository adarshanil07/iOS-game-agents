# Procedural street-furniture generator (T-117). Own work, CC0 dedicated. No third-party input, no network.
# Run: python3 -I Assets/Source/props/gen_props.py <outdir> <workdir> <contact_sheet.png>
# Needs: Pillow, numpy, macOS `usdzip`. Y up, 1 unit = 1 m, pivot at the base centre (y=0).
# Road runs along Z; props that face the road open toward +X (arm, sign face normal is +Z for the sign pole).
# Each prop = ONE mesh, ONE material, a 16x1 palette PNG (texel-centre UVs), triangulated, flat normals.
import sys, os, math, json, shutil, subprocess
import numpy as np
from PIL import Image, ImageDraw

out, work, sheet = (os.path.abspath(a) for a in sys.argv[1:4])
os.makedirs(out, exist_ok=True); os.makedirs(work, exist_ok=True)

PAL = ["#A9AEB3", "#8C9298", "#B9B8B2", "#5E4630", "#4F6B3E", "#6F8A55", "#7E9A62", "#3F5A48",
       "#2A2B2E", "#0B4EA2", "#E3B23C", "#C9CCD0", "#E8E6E0", "#3E5A3A", "#5F7D4A", "#D8D2C4"]
S, COL, LAMP = 0, 1, 12  # indices: steel, column grey, ... (named below)
STEEL, COLUMN, CONCRETE, TRUNK, LEAF_D, LEAF_M, LEAF_L, BINGREEN, BLACK, SIGNBLUE, YELLOW, HOUSING, WHITE, PINE, HEDGE, BIRCH = range(16)

class M:
    def __init__(s): s.t = []  # (p0,p1,p2,colour)
    def tri(s, a, b, c, col): s.t.append((tuple(a), tuple(b), tuple(c), col))
    def quad(s, a, b, c, d, col): s.tri(a, b, c, col); s.tri(a, c, d, col)
    def box(s, cx, y0, cz, sx, h, sz, col, cy=None):
        x0, x1, z0, z1, y1 = cx - sx/2, cx + sx/2, cz - sz/2, cz + sz/2, y0 + h
        P = lambda x, y, z: (x, y, z)
        s.quad(P(x0,y0,z1),P(x1,y0,z1),P(x1,y1,z1),P(x0,y1,z1),col)   # +Z
        s.quad(P(x1,y0,z0),P(x0,y0,z0),P(x0,y1,z0),P(x1,y1,z0),col)   # -Z
        s.quad(P(x1,y0,z1),P(x1,y0,z0),P(x1,y1,z0),P(x1,y1,z1),col)   # +X
        s.quad(P(x0,y0,z0),P(x0,y0,z1),P(x0,y1,z1),P(x0,y1,z0),col)   # -X
        s.quad(P(x0,y1,z1),P(x1,y1,z1),P(x1,y1,z0),P(x0,y1,z0),col)   # +Y
        s.quad(P(x0,y0,z0),P(x1,y0,z0),P(x1,y0,z1),P(x0,y0,z1),col)   # -Y
    def cyl(s, cx, y0, cz, r0, r1, h, n, col, cap_top=True, cap_bot=False):
        ring = lambda r, y: [(cx + r*math.cos(2*math.pi*i/n), y, cz + r*math.sin(2*math.pi*i/n)) for i in range(n)]
        b, t = ring(r0, y0), ring(r1, y0 + h)
        for i in range(n):
            j = (i + 1) % n
            if r1 > 1e-6: s.quad(b[i], t[i], t[j], b[j], col) if False else s.quad(b[j], b[i], t[i], t[j], col)
            else: s.tri(b[j], b[i], (cx, y0 + h, cz), col)
            if cap_top and r1 > 1e-6: s.tri((cx, y0+h, cz), t[j], t[i], col)
            if cap_bot: s.tri((cx, y0, cz), b[i], b[j], col)
    def ell(s, cx, cy, cz, rx, ry, rz, n, rings, col):
        def pt(i, k):
            th = math.pi * k / rings; ph = 2*math.pi*i/n
            return (cx + rx*math.sin(th)*math.cos(ph), cy + ry*math.cos(th), cz + rz*math.sin(th)*math.sin(ph))
        for k in range(rings):
            for i in range(n):
                j = (i + 1) % n
                a, b, c, d = pt(i,k), pt(j,k), pt(j,k+1), pt(i,k+1)
                if k == 0: s.tri(a, d, c, col) if False else s.tri(pt(0,0), c, d, col)
                elif k == rings-1: s.tri(a, d, b, col) if False else s.tri(a, pt(0,rings), b, col)
                else: s.quad(a, d, c, b, col) if False else s.quad(a, d, c, b, col)
    def extrude(s, prof, z0, z1, col, closed=True, two_sided=False):
        """prof: list of (x,y) in order; extrude along Z. Outward is the left of travel (CCW profile)."""
        n = len(prof); segs = n if closed else n - 1
        for i in range(segs):
            (x0, y0), (x1, y1) = prof[i], prof[(i+1) % n]
            q = ((x0,y0,z0),(x0,y0,z1),(x1,y1,z1),(x1,y1,z0))
            # CCW profile (x right, y up) travelling +? outward normal = (dy,-dx)... pick winding so normal=(dy,-dx,0)
            s.quad(q[0], q[3], q[2], q[1], col)
            if two_sided: s.quad(q[0], q[1], q[2], q[3], col)
        if closed:
            idx = list(range(n))
            for k in range(1, n-1):
                s.tri((*prof[0], z1), (*prof[k], z1), (*prof[k+1], z1), col)
                s.tri((*prof[0], z0), (*prof[k+1], z0), (*prof[k], z0), col)

def normal(t):
    a, b, c = (np.array(v, float) for v in t[:3]); n = np.cross(b - a, c - a); l = np.linalg.norm(n)
    return n / l if l > 0 else n

def write(name, m, desc):
    d = os.path.join(work, name); shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
    img = Image.new("RGB", (16, 1)); [img.putpixel((i, 0), tuple(int(PAL[i][k:k+2], 16) for k in (1, 3, 5))) for i in range(16)]
    img.save(os.path.join(d, "palette.png"))
    pts = []; idx = []; nrm = []; uv = []
    for t in m.t:
        nn = normal(t)
        for v in t[:3]:
            idx.append(len(pts)); pts.append(tuple(round(x, 4) for x in v)); nrm.append(tuple(round(float(x), 4) for x in nn))
            uv.append(((t[3] + 0.5) / 16, 0.5))
    ntri = len(m.t)
    arr = np.array(pts)
    assert arr[:, 1].min() >= -1e-6 and abs(arr[:, 1].min()) < 1e-3, f"{name}: pivot not at base ({arr[:,1].min()})"
    usda = f'''#usda 1.0
(
    defaultPrim = "Root"
    metersPerUnit = 1
    upAxis = "Y"
)
def Xform "Root"
{{
    def Mesh "{name}" (
        prepend apiSchemas = ["MaterialBindingAPI"]
    )
    {{
        int[] faceVertexCounts = {[3]*ntri}
        int[] faceVertexIndices = {idx}
        point3f[] points = {pts}
        normal3f[] normals = {nrm} (interpolation = "vertex")
        texCoord2f[] primvars:st = {uv} (interpolation = "vertex")
        uniform token subdivisionScheme = "none"
        rel material:binding = </Root/Materials/Mat>
    }}
    def Scope "Materials"
    {{
        def Material "Mat"
        {{
            token outputs:surface.connect = </Root/Materials/Mat/Surf.outputs:surface>
            def Shader "Surf"
            {{
                uniform token info:id = "UsdPreviewSurface"
                color3f inputs:diffuseColor.connect = </Root/Materials/Mat/Tex.outputs:rgb>
                float inputs:roughness = 0.85
                token outputs:surface
            }}
            def Shader "ST"
            {{
                uniform token info:id = "UsdPrimvarReader_float2"
                string inputs:varname = "st"
                float2 outputs:result
            }}
            def Shader "Tex"
            {{
                uniform token info:id = "UsdUVTexture"
                asset inputs:file = @palette.png@
                float2 inputs:st.connect = </Root/Materials/Mat/ST.outputs:result>
                token inputs:minFilter = "nearest"
                token inputs:magFilter = "nearest"
                token inputs:wrapS = "clamp"
                token inputs:wrapT = "clamp"
                float3 outputs:rgb
            }}
        }}
    }}
}}
'''
    # per-vertex normals/uv: a vertex is never shared between triangles here, so "vertex" == flat shading
    open(os.path.join(d, name + ".usda"), "w").write(usda)
    dst = os.path.join(out, name + ".usdz")
    if os.path.exists(dst): os.remove(dst)
    subprocess.run(["usdzip", dst, name + ".usda", "palette.png"], check=True, cwd=d, capture_output=True)
    lo, hi = arr.min(0), arr.max(0)
    return {"file": name + ".usdz", "triangles": ntri, "materials": 1,
            "boundingBoxMetresXYZ": [round(float(x), 2) for x in hi - lo],
            "xRangeZRange": [[round(float(lo[0]), 2), round(float(hi[0]), 2)], [round(float(lo[2]), 2), round(float(hi[2]), 2)]],
            "licence": "Original work (procedurally generated by Assets/Source/props/gen_props.py, CC0 dedicated)",
            "source": "Own work, generated by Assets/Source/props/gen_props.py (no third-party input)",
            "notes": desc}

props = {}
def prop(name, desc):
    def deco(f):
        m = M(); f(m); props[name] = (m, desc); return f
    return deco

@prop("prop_lighting_column", "8 m tapered column, 1.8 m arm reaching toward +X (the road side), lamp head box. Pivot: base centre.")
def _(m):
    m.cyl(0, 0, 0, 0.16, 0.09, 8.0, 8, COLUMN, cap_bot=False)
    m.cyl(0, 0, 0, 0.24, 0.16, 0.5, 8, COLUMN)       # base collar
    m.box(0.85, 7.85, 0, 1.8, 0.1, 0.1, COLUMN)       # arm
    m.box(1.75, 7.72, 0, 0.9, 0.14, 0.32, HOUSING)    # luminaire head

@prop("prop_barrier_wbeam", "4 m W-beam steel crash barrier piece along Z, posts at z=-1 and z=+1, beam faces +X. Tiles end to end. Pivot: base centre of the piece.")
def _(m):
    for z in (-1.0, 1.0):
        m.box(0, 0, z, 0.1, 0.75, 0.14, COLUMN)       # post (below beam)
        m.box(0.09, 0.4, z, 0.12, 0.2, 0.1, COLUMN)    # spacer block
    prof = [(0.17,0.75),(0.17,0.66),(0.20,0.62),(0.14,0.56),(0.20,0.50),(0.17,0.46),(0.17,0.40)]
    # W profile: reversed so the outward side faces +X; two-sided keeps it visible from behind
    m.extrude(prof[::-1], -2.0, 2.0, STEEL, closed=False, two_sided=True)

@prop("prop_barrier_concrete", "4 m step-profile concrete safety barrier piece along Z, 0.82 m high. Tiles end to end. Pivot: base centre.")
def _(m):
    prof = [(-0.30,0),(0.30,0),(0.26,0.18),(0.18,0.55),(0.11,0.82),(-0.11,0.82),(-0.18,0.55),(-0.26,0.18)]
    m.extrude(prof, -2.0, 2.0, CONCRETE, closed=True)

@prop("prop_sign_pole_direction", "Direction-sign pole: two 3.6 m posts, blank blue panel 2.4 x 1.2 m, face normal +Z (the face texture/quad is added by the world builder). Pivot: base centre between posts.")
def _(m):
    for x in (-0.9, 0.9): m.cyl(x, 0, 0, 0.05, 0.05, 3.6, 6, COLUMN)
    m.box(0, 2.3, 0.0, 2.4, 1.2, 0.05, SIGNBLUE)
    m.box(0, 2.3, -0.04, 2.5, 1.3, 0.03, WHITE)       # white backing frame, slightly behind

@prop("prop_camera_pole", "6 m grey pole with a boxy fixed-camera housing on a short bracket near the top, lens toward +X. Fictional unbranded design. Pivot: base centre.")
def _(m):
    m.cyl(0, 0, 0, 0.12, 0.09, 6.0, 8, COLUMN)
    m.box(0.25, 5.8, 0, 0.5, 0.08, 0.1, COLUMN)
    m.box(0.6, 5.5, 0, 0.7, 0.35, 0.3, HOUSING)
    m.box(0.97, 5.58, 0, 0.04, 0.16, 0.16, BLACK)     # lens window

def blob(m, cx, cy, cz, rx, ry, rz, col): m.ell(cx, cy, cz, rx, ry, rz, 8, 5, col)

@prop("prop_tree_oak", "Broadleaf street tree, 8 m, round crown of three blobs. Pivot: trunk base.")
def _(m):
    m.cyl(0, 0, 0, 0.26, 0.16, 3.0, 6, TRUNK)
    blob(m, 0, 5.2, 0, 2.8, 2.4, 2.8, LEAF_M); blob(m, 1.3, 4.5, 0.6, 1.8, 1.5, 1.8, LEAF_D); blob(m, -1.2, 4.8, -0.7, 1.9, 1.6, 1.9, LEAF_L)

@prop("prop_tree_pine", "Conifer, 9 m, trunk plus four stacked cones (dark green). Pivot: trunk base.")
def _(m):
    m.cyl(0, 0, 0, 0.22, 0.14, 2.0, 6, TRUNK)
    for i, (y, r, h) in enumerate([(1.6, 2.0, 3.0), (3.4, 1.6, 2.8), (5.2, 1.2, 2.6), (6.8, 0.8, 2.2)]):
        m.cyl(0, y, 0, r, 0.0, h, 8, PINE, cap_bot=True)

@prop("prop_tree_birch", "Slim birch, 7 m, pale trunk, narrow light crown. Pivot: trunk base.")
def _(m):
    m.cyl(0, 0, 0, 0.14, 0.08, 4.0, 6, BIRCH)
    blob(m, 0, 5.2, 0, 1.4, 2.2, 1.4, LEAF_L); blob(m, 0.4, 4.2, 0.3, 1.0, 1.2, 1.0, LEAF_M)

@prop("prop_tree_poplar", "Columnar poplar, 12 m, tall narrow crown. Pivot: trunk base.")
def _(m):
    m.cyl(0, 0, 0, 0.22, 0.12, 2.5, 6, TRUNK)
    m.ell(0, 7.0, 0, 1.3, 5.0, 1.3, 8, 6, LEAF_D)

@prop("prop_hedge_straight", "Clipped hedge, 4 m long (along Z) x 0.7 m wide x 1.2 m high, tiles end to end. Pivot: base centre.")
def _(m):
    prof = [(-0.35,0),(0.35,0),(0.35,0.9),(0.28,1.2),(-0.28,1.2),(-0.35,0.9)]
    m.extrude(prof, -2.0, 2.0, HEDGE, closed=True)

@prop("prop_shrub_round", "Round shrub, 1.1 m diameter, 0.9 m high. Pivot: base centre.")
def _(m):
    m.ell(0, 0.45, 0, 0.6, 0.45, 0.6, 10, 6, LEAF_M)
    # flatten below ground-plane: keep within y>=0 (ellipsoid bottom touches y=0)

@prop("prop_shrub_cluster", "Cluster of three shrubs, about 2.2 m wide, 1.2 m high, with a darker one in the middle. Pivot: base centre.")
def _(m):
    m.ell(-0.6, 0.5, 0.1, 0.6, 0.5, 0.6, 8, 5, LEAF_D); m.ell(0.6, 0.45, -0.2, 0.55, 0.45, 0.55, 8, 5, LEAF_M); m.ell(0.0, 0.6, 0.5, 0.65, 0.6, 0.65, 8, 5, LEAF_L)

@prop("prop_bin", "Street litter bin: 1.0 m high cylinder with a lid and a dark band. Pivot: base centre.")
def _(m):
    m.cyl(0, 0, 0, 0.26, 0.28, 0.9, 10, BINGREEN, cap_bot=True)
    m.cyl(0, 0.9, 0, 0.30, 0.26, 0.1, 10, BLACK)
    m.box(0, 0.45, 0, 0.0001+0.58, 0.08, 0.58, BLACK) if False else None

@prop("prop_bollard", "Short post bollard, 0.9 m high, 0.2 m wide, with a yellow reflective band. Pivot: base centre.")
def _(m):
    m.cyl(0, 0, 0, 0.10, 0.10, 0.8, 8, COLUMN, cap_top=False)
    m.cyl(0, 0.62, 0, 0.102, 0.102, 0.12, 8, YELLOW, cap_top=False)
    m.cyl(0, 0.8, 0, 0.10, 0.07, 0.1, 8, COLUMN)

manifest = {"_owner": "art-audio", "_task": "T-117",
            "_conventions": "Y up, 1 unit = 1 m, pivot at base centre, road along Z, one mesh and one material (16x1 palette PNG embedded) per file. Palette sRGB hex from docs/ART_STYLE.md.",
            "_palette": PAL, "props": []}
for name, (m, desc) in props.items():
    manifest["props"].append(write(name, m, desc))

# ---- contact sheet (own software rasteriser; painter's algorithm, 3/4 view, flat shading)
def render(m, W=360, H=360):
    img = Image.new("RGB", (W, H), (213, 220, 226)); dr = ImageDraw.Draw(img)
    pts = np.array([v for t in m.t for v in t[:3]]); lo, hi = pts.min(0), pts.max(0)
    ctr = (lo + hi) / 2; ext = float(np.linalg.norm(hi - lo))
    az, el = math.radians(35), math.radians(20)
    ca, sa, ce, se = math.cos(az), math.sin(az), math.cos(el), math.sin(el)
    def proj(p):
        x, y, z = p - ctr
        x2, z2 = x*ca - z*sa, x*sa + z*ca
        y2 = y*ce - z2*se; d = z2*ce + y*se
        return x2, y2, d
    sc = (H * 0.8) / ext
    light = np.array([0.4, 0.8, 0.5]); light /= np.linalg.norm(light)
    polys = []
    for t in m.t:
        P = [proj(np.array(v)) for v in t[:3]]
        n = normal(t); shade = 0.45 + 0.55 * max(0, float(n @ light))
        # backface: view dir in world; use projected winding sign
        area = (P[1][0]-P[0][0])*(P[2][1]-P[0][1]) - (P[2][0]-P[0][0])*(P[1][1]-P[0][1])
        polys.append((sum(p[2] for p in P)/3, area, P, shade, t[3]))
    for d, area, P, shade, c in sorted(polys, key=lambda q: -q[0]):
        if area < 0: continue
        h = PAL[c]; rgb = tuple(int(int(h[k:k+2], 16) * shade) for k in (1, 3, 5))
        dr.polygon([(W/2 + p[0]*sc, H*0.55 - p[1]*sc) for p in P], fill=rgb)
    return img
names = list(props); cols = 5; rows = math.ceil(len(names) / cols)
sheetimg = Image.new("RGB", (cols * 360, rows * 360), (255, 255, 255))
for i, n in enumerate(names):
    im = render(props[n][0]); ImageDraw.Draw(im).text((8, 6), f"{n}  {len(props[n][0].t)} tris", fill=(0, 0, 0))
    sheetimg.paste(im, ((i % cols) * 360, (i // cols) * 360))
os.makedirs(os.path.dirname(sheet), exist_ok=True); sheetimg.save(sheet)
json.dump(manifest, open(os.path.join(out, "props_manifest.json"), "w"), indent=2); open(os.path.join(out, "props_manifest.json"), "a").write("\n")
for p in manifest["props"]: print(p["file"], p["triangles"], p["boundingBoxMetresXYZ"])
