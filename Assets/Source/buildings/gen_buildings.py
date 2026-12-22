# Procedural building facade kit (T-134). Own work, CC0 dedicated. Wall texture bases are the already-credited
# Poly Haven CC0 albedo tiles in Resources/Materials (brick, render, cladding, concrete, roof_tile); windows, doors,
# shopfronts etc. are drawn here with Pillow. No text, numbers, logos or signage anywhere.
# Run: python3 -I Assets/Source/buildings/gen_buildings.py <Resources/Buildings dir> <workdir> <contact_sheet.png>
# Needs: Pillow, numpy, macOS `usdzip`. Y up, 1 unit = 1 m, pivot at the base centre (y=0), FRONT FACE = +Z.
import sys, os, math, json, shutil, subprocess, random
import numpy as np
from PIL import Image, ImageDraw, ImageFilter

out, work, sheet = (os.path.abspath(a) for a in sys.argv[1:4])
MATS = os.path.join(os.path.dirname(out), "Materials")
os.makedirs(out, exist_ok=True); os.makedirs(work, exist_ok=True)
CELL, GRID, ATLAS = 256, 4, 1024
BAY_W, BAY_H = 2.5, 2.6            # logical metres one atlas cell represents (stretched to the real bay)
NAMES = ["plain", "window", "window_pair", "door", "glazing_large", "roller_door", "balcony", "stair_window",
         "plinth", "trim_stone", "plain_b", "window_blind", "far_front", "far_side", "far_roof", "gable_end"]
CODE = {"P": 0, "W": 1, "D": 2, "O": 3, "G": 4, "R": 5, "B": 6, "S": 7, "L": 8, "T": 9, "p": 10, "b": 11}

def mat(name):
    return Image.open(os.path.join(MATS, f"mat_{name}_albedo.jpg")).convert("RGB")

def tint(img, rgb, k=0.35):
    a = np.asarray(img, float); t = np.array(rgb, float)
    return Image.fromarray(np.clip(a * (1 - k) + (a * t / 128.0) * k + 0 , 0, 255).astype(np.uint8))

def mult(img, rgb):
    a = np.asarray(img, float) * (np.array(rgb, float) / 255.0)
    return Image.fromarray(np.clip(a, 0, 255).astype(np.uint8))

class Style:
    def __init__(s, base, frame, door, glass, trim, rgbmul=(255, 255, 255)):
        s.base = mult(mat(base).resize((CELL, CELL), Image.LANCZOS), rgbmul)
        s.frame, s.door, s.glass, s.trim = frame, door, glass, trim

def sup(img): return img.resize((CELL * 2, CELL * 2), Image.BICUBIC)

def window(d, x0, y0, x1, y1, st, blind=False):
    # reveal shadow, sill, lintel, frame, glass with reflection streak, mullion
    d.rectangle([x0 - 6, y0 - 6, x1 + 6, y1 + 6], fill=(40, 36, 34))
    d.rectangle([x0 - 14, y1 + 6, x1 + 14, y1 + 20], fill=st.trim)            # sill
    d.rectangle([x0 - 12, y0 - 24, x1 + 12, y0 - 8], fill=st.trim)           # lintel
    d.rectangle([x0, y0, x1, y1], fill=st.frame)
    g = (x0 + 10, y0 + 10, x1 - 10, y1 - 10)
    d.rectangle(g, fill=st.glass)
    h = g[3] - g[1]
    for i in range(h):                                                       # sky gradient on glass
        k = i / h; c = tuple(int(st.glass[j] * (1 - 0.35 * k) + 40 * k) for j in range(3))
        d.line([g[0], g[1] + i, g[2], g[1] + i], fill=c)
    d.polygon([(g[0] + 8, g[3]), (g[0] + 60, g[1]), (g[0] + 90, g[1]), (g[0] + 38, g[3])], fill=tuple(min(255, v + 28) for v in st.glass))
    if blind: d.rectangle([g[0], g[1], g[2], g[1] + int(h * 0.55)], fill=(214, 206, 188))
    mx = (x0 + x1) // 2
    d.rectangle([mx - 5, y0, mx + 5, y1], fill=st.frame)
    d.rectangle([x0, y0 + int((y1 - y0) * 0.30) - 4, x1, y0 + int((y1 - y0) * 0.30) + 4], fill=st.frame)

def cell_img(kind, st):
    im = sup(st.base); d = ImageDraw.Draw(im); S = CELL * 2
    if kind in ("window", "window_blind"):
        window(d, int(S * .27), int(S * .26), int(S * .73), int(S * .76), st, blind=(kind == "window_blind"))
    elif kind == "window_pair":
        window(d, int(S * .08), int(S * .28), int(S * .46), int(S * .74), st); window(d, int(S * .54), int(S * .28), int(S * .92), int(S * .74), st)
    elif kind == "door":
        x0, x1, y0, y1 = int(S * .30), int(S * .70), int(S * .18), S
        d.rectangle([x0 - 24, y0 - 40, x1 + 24, y0 - 10], fill=st.trim)       # canopy / porch lintel
        d.rectangle([x0 - 8, y0 - 8, x1 + 8, y1], fill=(40, 36, 34))
        d.rectangle([x0, y0, x1, y1], fill=st.door)
        d.rectangle([x0 + 16, y0 + 18, x1 - 16, y0 + int((y1 - y0) * .42)], fill=st.glass)
        d.rectangle([x0 + 16, y0 + int((y1 - y0) * .55), x1 - 16, y1 - 30], outline=tuple(int(c * .8) for c in st.door), width=6)
        d.ellipse([x1 - 36, int(S * .62), x1 - 22, int(S * .62) + 14], fill=(190, 175, 120))
        d.rectangle([x0 - 20, y1 - 14, x1 + 20, y1], fill=st.trim)            # step
    elif kind == "glazing_large":
        d.rectangle([0, int(S * .06), S, int(S * .30)], fill=st.trim)         # blank fascia band: deliberately empty
        d.rectangle([0, int(S * .30), S, int(S * .86)], fill=st.frame)
        g = (14, int(S * .33), S - 14, int(S * .83))
        for i in range(g[3] - g[1]):
            k = i / (g[3] - g[1]); d.line([g[0], g[1] + i, g[2], g[1] + i], fill=tuple(int(st.glass[j] * (1 - .3 * k) + 30 * k) for j in range(3)))
        for fx in (S // 3, 2 * S // 3): d.rectangle([fx - 5, g[1], fx + 5, g[3]], fill=st.frame)
        d.polygon([(40, g[3]), (150, g[1]), (200, g[1]), (90, g[3])], fill=tuple(min(255, v + 25) for v in st.glass))
        d.rectangle([0, int(S * .86), S, S], fill=tuple(int(c * .7) for c in st.trim))  # stall riser
    elif kind == "roller_door":
        x0, x1, y0 = int(S * .12), int(S * .88), int(S * .12)
        d.rectangle([x0 - 10, y0 - 10, x1 + 10, S], fill=(50, 50, 52))
        d.rectangle([x0, y0, x1, S], fill=st.door)
        for y in range(y0 + 12, S, 22): d.line([x0, y, x1, y], fill=tuple(int(c * .72) for c in st.door), width=4)
        d.rectangle([x0, y0, x1, y0 + 18], fill=(70, 70, 72))
    elif kind == "balcony":
        x0, x1, y0, y1 = int(S * .12), int(S * .88), int(S * .08), int(S * .78)
        d.rectangle([x0 - 8, y0 - 8, x1 + 8, y1 + 8], fill=(40, 36, 34))
        d.rectangle([x0, y0, x1, y1], fill=st.frame); d.rectangle([x0 + 10, y0 + 10, x1 - 10, y1 - 10], fill=st.glass)
        d.rectangle([(x0 + x1) // 2 - 5, y0, (x0 + x1) // 2 + 5, y1], fill=st.frame)
        d.rectangle([0, int(S * .70), S, int(S * .96)], fill=(86, 92, 98))     # glass-and-steel railing panel
        d.rectangle([0, int(S * .70), S, int(S * .73)], fill=(150, 154, 158)); d.rectangle([0, int(S * .94), S, S], fill=st.trim)
        for x in range(10, S, 34): d.line([x, int(S * .73), x, int(S * .94)], fill=(120, 126, 132), width=4)
    elif kind == "stair_window":
        window(d, int(S * .38), int(S * .08), int(S * .62), int(S * .92), st)
    elif kind == "plinth":
        d.rectangle([0, int(S * .70), S, S], fill=tuple(int(c * .55) for c in st.trim)); d.rectangle([0, int(S * .66), S, int(S * .70)], fill=(30, 30, 30))
    elif kind == "trim_stone":
        n = np.random.default_rng(3).normal(0, 6, (S, S, 1)); base = np.array(st.trim, float)
        im = Image.fromarray(np.clip(base + n, 0, 255).astype(np.uint8)); d = ImageDraw.Draw(im)
        d.line([0, S // 2, S, S // 2], fill=tuple(int(c * .8) for c in st.trim), width=3)
    elif kind == "plain_b":
        a = np.asarray(im, float); yy = np.linspace(1, 0.82, S)[:, None, None]
        im = Image.fromarray(np.clip(a * yy, 0, 255).astype(np.uint8)); d = ImageDraw.Draw(im)
        d.rectangle([int(S * .70), int(S * .55), int(S * .76), int(S * .80)], fill=(36, 36, 38))   # downpipe
    elif kind == "gable_end":
        window(d, int(S * .38), int(S * .46), int(S * .62), int(S * .78), st)
    elif kind == "far_roof":
        n = np.random.default_rng(5).normal(0, 9, (S, S, 1)); im = Image.fromarray(np.clip(np.array([112, 112, 108], float) + n, 0, 255).astype(np.uint8))
    return im.resize((CELL, CELL), Image.LANCZOS)

def build_atlas(st, front, side, back, rows_h):
    cells = {k: cell_img(k, st) for k in NAMES if not k.startswith("far_") or k == "far_roof"}
    def compose(grid, w_m):
        # bake one far-LOD face from a grid of code letters (rows top to bottom)
        rows = len(grid); cols = len(grid[0]); img = Image.new("RGB", (CELL, CELL))
        for r, line in enumerate(grid):
            for c, ch in enumerate(line):
                x0, x1 = c * CELL // cols, (c + 1) * CELL // cols; y0, y1 = r * CELL // rows, (r + 1) * CELL // rows
                img.paste(cells[NAMES[CODE[ch]]].resize((x1 - x0, y1 - y0), Image.BILINEAR), (x0, y0))
        return img
    cells["far_front"] = compose(front, 0); cells["far_side"] = compose(side, 0)
    atlas = Image.new("RGB", (ATLAS, ATLAS))
    for i, k in enumerate(NAMES): atlas.paste(cells[k], ((i % GRID) * CELL, (i // GRID) * CELL))
    return atlas, cells

class Mesh:
    def __init__(s): s.t = []   # (p0,p1,p2,uv0,uv1,uv2)
    def quad(s, a, b, c, d, uvs): s.t.append((a, b, c, uvs[0], uvs[1], uvs[2])); s.t.append((a, c, d, uvs[0], uvs[2], uvs[3]))

def cell_uv(i, a0=0.0, b0=0.0, a1=1.0, b1=1.0):
    col, row = i % GRID, i // GRID; e = 0.004; w = 1.0 / GRID
    f = lambda a, b: ((col + e * 0 + (e + a * (1 - 2 * e))) * w, 1 - (row + 1 - (e + b * (1 - 2 * e))) * w)
    return [f(a0, b0), f(a1, b0), f(a1, b1), f(a0, b1)]

def add(p, q): return tuple(p[i] + q[i] for i in range(3))
def mul(p, k): return tuple(p[i] * k for i in range(3))

def face(m, origin, right, up, grid, row_h, bay_w, uvmode="bay"):
    """grid rows top to bottom; right/up are unit vectors; origin = bottom-left corner as seen from outside."""
    nrows = len(grid); y = sum(row_h)
    for r, line in enumerate(grid):
        y -= row_h[r]
        for c, ch in enumerate(line):
            p00 = add(add(origin, mul(right, c * bay_w)), mul(up, y)); p10 = add(p00, mul(right, bay_w))
            p11 = add(p10, mul(up, row_h[r])); p01 = add(p00, mul(up, row_h[r]))
            m.quad(p00, p10, p11, p01, cell_uv(CODE[ch]))

def box(m, cx, y0, cz, sx, h, sz, cellidx, top=True):
    x0, x1, z0, z1, y1 = cx - sx / 2, cx + sx / 2, cz - sz / 2, cz + sz / 2, y0 + h
    uv = cell_uv(cellidx); P = lambda x, y, z: (x, y, z)
    m.quad(P(x0, y0, z1), P(x1, y0, z1), P(x1, y1, z1), P(x0, y1, z1), uv)
    m.quad(P(x1, y0, z0), P(x0, y0, z0), P(x0, y1, z0), P(x1, y1, z0), uv)
    m.quad(P(x1, y0, z1), P(x1, y0, z0), P(x1, y1, z0), P(x1, y1, z1), uv)
    m.quad(P(x0, y0, z0), P(x0, y0, z1), P(x0, y1, z1), P(x0, y1, z0), uv)
    if top: m.quad(P(x0, y1, z1), P(x1, y1, z1), P(x1, y1, z0), P(x0, y1, z0), uv)

# name: (W, D, row heights, front, side, back, wall base, style args, extras)
def mk(base, frame, door, glass, trim, rgbmul=(255, 255, 255)): return Style(base, frame, door, glass, trim, rgbmul)
TYPES = {
  "semi": dict(W=10, D=8, rows=[2.6, 2.6], front=["WOOW", "WWWW"], side=["PWP", "bWb"], back=["WWWW", "WWWW"], roof="gabled", canopy=True,
               st=lambda: mk("brick", (236, 236, 230), (46, 74, 98), (66, 84, 100), (196, 192, 182))),
  "terrace": dict(W=15, D=7, rows=[2.6, 2.7], front=["OWOWOW", "WWWWWW"], side=["PPP", "PWP"], back=["WWWWWW", "WWWWWW"], roof="gabled", canopy=True,
               st=lambda: mk("brick", (230, 228, 220), (112, 36, 40), (60, 76, 92), (186, 182, 172), (205, 185, 175))),
  "retail": dict(W=30, D=20, rows=[3.8, 2.2], front=["GGGGOGGGGGGG", "pppppppppppp"], side=["PPPRPPPP", "pppppppp"], back=["PPRPPPPPPPPP", "pppppppppppp"],
               roof="flat", canopy=False, st=lambda: mk("cladding", (60, 64, 68), (60, 64, 68), (70, 92, 110), (150, 152, 150), (215, 215, 220))),
  "industrial": dict(W=25, D=15, rows=[5.0, 3.0], front=["RRPPRRPOPP", "WPWPWPWPWP"], side=["PPRPPP", "WPWPWP"], back=["PPPRPPPPPP", "WPWPWPWPWP"],
               roof="flat", canopy=False, st=lambda: mk("cladding", (70, 74, 78), (86, 98, 112), (80, 96, 108), (140, 142, 140), (165, 175, 160))),
  "flats": dict(W=20, D=12, rows=[3.0, 3.0, 3.0, 3.0], front=["WWWOSWWW", "BWBSSBWB", "WBWSSWBW", "BWBSSBWB"], side=["PPPPP", "PWPWP", "PWPWP", "PWPWP"],
               back=["WWWSSWWW", "WWWSSWWW", "WWWSSWWW", "WWWSSWWW"], roof="hipped", canopy=True,
               st=lambda: mk("render", (80, 86, 92), (50, 80, 70), (74, 92, 108), (178, 174, 166), (235, 225, 210))),
}

def build(name, T, lod, cells_far=None):
    W, D, rows, H = T["W"], T["D"], T["rows"], sum(T["rows"])
    m = Mesh(); hw, hd = W / 2, D / 2
    fr, sd, bk = T["front"], T["side"], T["back"]
    fbay, sbay = W / len(fr[0]), D / len(sd[0])
    if lod == 0:
        face(m, (-hw, 0, hd), (1, 0, 0), (0, 1, 0), fr, rows, fbay)
        face(m, (hw, 0, -hd), (-1, 0, 0), (0, 1, 0), bk, rows, W / len(bk[0]))
        face(m, (-hw, 0, -hd), (0, 0, 1), (0, 1, 0), sd, rows, sbay)
        face(m, (hw, 0, hd), (0, 0, -1), (0, 1, 0), sd, rows, sbay)
        # trim: plinth skirt, doors canopies, balcony slabs, coping on flat roofs
        for (cx, cz, sx, sz) in [(0, hd + .05, W + .2, .1), (0, -hd - .05, W + .2, .1), (-hw - .05, 0, .1, D), (hw + .05, 0, .1, D)]:
            box(m, cx, 0, cz, sx, .35, sz, 8, top=True)
        for r, line in enumerate(fr):
            yb = sum(rows[r + 1:])
            for c, ch in enumerate(line):
                cx = -hw + (c + .5) * fbay
                if ch == "O" and T["canopy"]: box(m, cx, yb + rows[r] * .78, hd + .35, fbay * .66, .08, .75, 9)
                if ch == "B": box(m, cx, yb, hd + .45, fbay * .98, .12, .9, 9)
        if T["roof"] == "flat":
            for (cx, cz, sx, sz) in [(0, hd + .04, W + .2, .16), (0, -hd - .04, W + .2, .16), (-hw - .04, 0, .16, D), (hw + .04, 0, .16, D)]:
                box(m, cx, H, cz, sx, .3, sz, 9, top=True)
    elif lod == 1:
        face(m, (-hw, 0, hd), (1, 0, 0), (0, 1, 0), fr, rows, fbay)
        for (o, rt) in [((hw, 0, -hd), (-1, 0, 0)), ((-hw, 0, -hd), (0, 0, 1)), ((hw, 0, hd), (0, 0, -1))]:
            ln = W if rt[0] else D
            for_cell = 13
            m.quad(o, add(o, mul(rt, ln)), add(add(o, mul(rt, ln)), (0, H, 0)), add(o, (0, H, 0)), cell_uv(for_cell))
    else:
        for (o, rt, ln, ci) in [((-hw, 0, hd), (1, 0, 0), W, 12), ((hw, 0, -hd), (-1, 0, 0), W, 13),
                                ((-hw, 0, -hd), (0, 0, 1), D, 13), ((hw, 0, hd), (0, 0, -1), D, 13)]:
            m.quad(o, add(o, mul(rt, ln)), add(add(o, mul(rt, ln)), (0, H, 0)), add(o, (0, H, 0)), cell_uv(ci))
    lid = cell_uv(14)
    m.quad((-hw, H, hd), (hw, H, hd), (hw, H, -hd), (-hw, H, -hd), lid)
    return m

# ---- roofs: pivot at footprint centre at eave height, ridge along X, footprint 12 x 8 m, rise 2.6 m; scale X, Z, Y to fit.
RW, RD, RISE, RIDGE_UV = 12.0, 8.0, 2.6, 2.0
def roof(kind, lod):
    tile, gable = Mesh(), Mesh()
    ov = 0.35 if lod == 0 else 0.0; hw, hd = RW / 2, RD / 2
    uvm = lambda x, s: (x / RIDGE_UV, s / RIDGE_UV)
    def slope(pts):  # pts: 4 3D points CCW seen from above/outside; uv in metres/2
        a, b, c = pts[0], pts[1], pts[2]
        ux = np.array(b, float) - np.array(a, float); uy = np.array(pts[3], float) - np.array(a, float)
        e1 = ux / np.linalg.norm(ux); e2 = uy - e1 * (uy @ e1); e2 /= np.linalg.norm(e2)
        uv = [((np.array(p, float) - np.array(a, float)) @ e1 / RIDGE_UV, (np.array(p, float) - np.array(a, float)) @ e2 / RIDGE_UV) for p in pts]
        tile.quad(*pts, uv)
    def tri(m, p, q, r, uv): m.t.append((p, q, r, uv[0], uv[1], uv[2]))
    if kind == "gabled":
        x0, x1 = -hw - (ov if lod == 0 else 0), hw + (ov if lod == 0 else 0); zf = hd + ov; zb = -hd - ov
        ye = -0.12 if lod == 0 else 0.0; ydrop = RISE * (ov / hd)
        # slopes extend beyond the eave by the overhang along the slope line
        slope([(x0, -ydrop, zf), (x1, -ydrop, zf), (x1, RISE, 0), (x0, RISE, 0)])
        slope([(x1, -ydrop, zb), (x0, -ydrop, zb), (x0, RISE, 0), (x1, RISE, 0)])
        if lod == 0:  # underside soffit so the overhang is not see-through
            slope([(x1, -ydrop - .05, zf), (x0, -ydrop - .05, zf), (x0, RISE - .05, 0), (x1, RISE - .05, 0)])
            slope([(x0, -ydrop - .05, zb), (x1, -ydrop - .05, zb), (x1, RISE - .05, 0), (x0, RISE - .05, 0)])
        tri(gable, (hw, 0, hd), (hw, 0, -hd), (hw, RISE, 0), [(0, 0), (1, 0), (.5, .5)])
        tri(gable, (-hw, 0, -hd), (-hw, 0, hd), (-hw, RISE, 0), [(0, 0), (1, 0), (.5, .5)])
    else:  # hipped: ridge length RW - RD along X
        rl = (RW - RD) / 2; ydrop = RISE * ov / hd
        zf, zb, xl, xr = hd + ov, -hd - ov, -hw - ov, hw + ov
        slope([(xl, -ydrop, zf), (xr, -ydrop, zf), (rl, RISE, 0), (-rl, RISE, 0)])
        slope([(xr, -ydrop, zb), (xl, -ydrop, zb), (-rl, RISE, 0), (rl, RISE, 0)])
        # hip ends as triangles
        for (p, q, r) in [((xr, -ydrop, zf), (xr, -ydrop, zb), (rl, RISE, 0)), ((xl, -ydrop, zb), (xl, -ydrop, zf), (-rl, RISE, 0))]:
            a_, b_ = np.array(q, float) - np.array(p, float), np.array(r, float) - np.array(p, float)
            e1 = a_ / np.linalg.norm(a_); e2 = b_ - e1 * (b_ @ e1); e2 /= np.linalg.norm(e2)
            tile.t.append((p, q, r, (0, 0), (np.linalg.norm(a_) / RIDGE_UV, 0), ((b_ @ e1) / RIDGE_UV, (b_ @ e2) / RIDGE_UV)))
    return tile, gable

def usd_mesh(name, m, matname):
    idx, pts, nrm, uv = [], [], [], []
    for t in m.t:
        a, b, c = (np.array(v, float) for v in t[:3]); n = np.cross(b - a, c - a); l = np.linalg.norm(n); n = n / l if l else n
        for k in range(3):
            idx.append(len(pts)); pts.append(tuple(round(float(x), 4) for x in t[k])); nrm.append(tuple(round(float(x), 4) for x in n))
            uv.append(tuple(round(float(x), 5) for x in t[3 + k]))
    return f'''    def Mesh "{name}" (
        prepend apiSchemas = ["MaterialBindingAPI"]
    )
    {{
        int[] faceVertexCounts = {[3] * len(m.t)}
        int[] faceVertexIndices = {idx}
        point3f[] points = {pts}
        normal3f[] normals = {nrm} (interpolation = "vertex")
        texCoord2f[] primvars:st = {uv} (interpolation = "vertex")
        uniform token subdivisionScheme = "none"
        rel material:binding = </Root/Materials/{matname}>
    }}
'''

def usd_mat(matname, tex, rough=0.9):
    return f'''        def Material "{matname}"
        {{
            token outputs:surface.connect = </Root/Materials/{matname}/Surf.outputs:surface>
            def Shader "Surf"
            {{
                uniform token info:id = "UsdPreviewSurface"
                color3f inputs:diffuseColor.connect = </Root/Materials/{matname}/Tex.outputs:rgb>
                float inputs:roughness = {rough}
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
                asset inputs:file = @{tex}@
                float2 inputs:st.connect = </Root/Materials/{matname}/ST.outputs:result>
                token inputs:wrapS = "{'clamp' if tex.startswith('atlas') else 'repeat'}"
                token inputs:wrapT = "{'clamp' if tex.startswith('atlas') else 'repeat'}"
                float3 outputs:rgb
            }}
        }}
'''

def write_usdz(fname, meshes, mats, files):
    """meshes: [(primname, Mesh, matname)]; mats: [(matname, texname)]; files: {name: PIL image or path}"""
    d = os.path.join(work, fname); shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
    for n, im in files.items(): im.save(os.path.join(d, n), quality=88) if n.endswith("jpg") else im.save(os.path.join(d, n))
    body = "".join(usd_mesh(*x) for x in meshes)
    ms = "".join(usd_mat(a, b) for a, b in mats)
    open(os.path.join(d, fname + ".usda"), "w").write(f'#usda 1.0\n(\n    defaultPrim = "Root"\n    metersPerUnit = 1\n    upAxis = "Y"\n)\ndef Xform "Root"\n{{\n{body}    def Scope "Materials"\n    {{\n{ms}    }}\n}}\n')
    dst = os.path.join(out, fname + ".usdz")
    if os.path.exists(dst): os.remove(dst)
    subprocess.run(["usdzip", dst, fname + ".usda"] + list(files), check=True, cwd=d, capture_output=True)
    allp = np.array([v for _, m, _ in meshes for t in m.t for v in t[:3]])
    return dict(file=fname + ".usdz", triangles=sum(len(m.t) for _, m, _ in meshes), bytes=os.path.getsize(dst),
                boundingBoxMetresXYZ=[round(float(x), 2) for x in allp.max(0) - allp.min(0)],
                minY=round(float(allp[:, 1].min()), 3))

manifest = {"_owner": "art-audio", "_task": "T-134",
            "_conventions": "Y up, 1 unit = 1 m, pivot at base centre (roofs: eave level, footprint centre), FRONT face = +Z, back = -Z. Ridge of roofs runs along X. Atlas v is bottom-up (USD).",
            "_atlas": {"sizePx": ATLAS, "grid": GRID, "cellPx": CELL, "cellLogicalMetresWxH": [BAY_W, BAY_H], "insetUV": 0.004, "cells": {str(i): n for i, n in enumerate(NAMES)},
                       "note": "Same 16-cell layout in every bld_*_atlas.jpg. Cells 0..11 are single bays (stretched to the real bay size). 12..13 are baked far faces for LOD1/2, 14 is the flat roof, 15 is a gable-end wall with attic window."},
            "buildings": [], "roofs": []}
atlases = {}; rendered = {}
for name, T in TYPES.items():
    st = T["st"](); atlas, cells = build_atlas(st, T["front"], T["side"], T["back"], T["rows"])
    atlases[name] = atlas
    atlas.save(os.path.join(out, f"bld_{name}_atlas.jpg"), quality=88)
    for lod in (0, 1, 2):
        m = build(name, T, lod); rendered[(name, lod)] = m
        info = write_usdz(f"bld_{name}_lod{lod}", [("walls", m, "Facade")], [("Facade", "atlas.jpg")], {"atlas.jpg": atlas})
        info.update(lod=lod, type=name, footprintWxD=[T["W"], T["D"]], height=sum(T["rows"]), roofHint={"gabled": "roof_gabled", "hipped": "roof_hipped", "flat": "flat roof built in"}[T["roof"]])
        manifest["buildings"].append(info)
roof_tex = mat("roof_tile").resize((256, 256), Image.LANCZOS)
roofs = {}
for kind in ("gabled", "hipped"):
    for lod in (0, 1, 2):
        tile, gable = roof(kind, lod)
        if kind == "hipped": meshes = [("roof_tile", tile, "Tile")]; mats_ = [("Tile", "roof.jpg")]; files = {"roof.jpg": roof_tex}
        else:
            ga = Image.new("RGB", (16, 16), (214, 208, 196)) if False else None
            meshes = [("roof_tile", tile, "Tile"), ("gable_wall", gable, "Wall")]; mats_ = [("Tile", "roof.jpg"), ("Wall", "wall.png")]
            files = {"roof.jpg": roof_tex, "wall.png": Image.new("RGB", (8, 8), (184, 120, 98))}
        info = write_usdz(f"bld_roof_{kind}_lod{lod}", meshes, mats_, files)
        info.update(lod=lod, type=f"roof_{kind}", footprintWxD=[RW, RD], height=RISE, notes="Scale X and Z to the footprint, Y to the pitch. Gable end triangles are mesh 'gable_wall' (rebind to the building's atlas cell 15 or leave the plain brick colour)." if kind == "gabled" else "Scale X and Z to the footprint, Y to the pitch.")
        manifest["roofs"].append(info); roofs[(kind, lod)] = (tile, gable)
with open(os.path.join(out, "buildings_manifest.json"), "w") as f: json.dump(manifest, f, indent=2); f.write("\n")

# ---------------- contact sheet: own software textured rasteriser (flat light, no PBR)
def render(parts, W=520, H=420, az=-32, el=22):
    """parts: list of (Mesh, PIL texture, tex_wrap, offset(xyz), scale(xyz))."""
    img = np.full((H, W, 3), (205, 214, 222), np.uint8); zb = np.full((H, W), 1e9)
    allp = np.array([np.array(v) * sc + off for m, _, _, off, sc in parts for t in m.t for v in t[:3]])
    lo, hi = allp.min(0), allp.max(0); ctr = (lo + hi) / 2; ext = np.linalg.norm(hi - lo)
    a, e = math.radians(az), math.radians(el); ca, sa, ce, se = math.cos(a), math.sin(a), math.cos(e), math.sin(e)
    def proj(p):
        x, y, z = p - ctr; x2, z2 = x * ca - z * sa, x * sa + z * ca
        return np.array([W / 2 + (x2) * (H * .82 / ext), H * .56 - (y * ce - z2 * se) * (H * .82 / ext), -(z2 * ce + y * se)])
    light = np.array([0.35, 0.8, 0.5]); light /= np.linalg.norm(light)
    for m, tex, wrap, off, sc in parts:
        T = np.asarray(tex); th, tw = T.shape[:2]
        for t in m.t:
            P3 = [np.array(v) * sc + off for v in t[:3]]; P = [proj(p) for p in P3]
            n = np.cross(P3[1] - P3[0], P3[2] - P3[0]); n = n / (np.linalg.norm(n) or 1)
            area = (P[1][0] - P[0][0]) * (P[2][1] - P[0][1]) - (P[2][0] - P[0][0]) * (P[1][1] - P[0][1])
            if area >= 0: continue    # screen y is down, so front faces have negative area
            shade = 0.55 + 0.45 * max(0, float(n @ light))
            xs = [p[0] for p in P]; ys = [p[1] for p in P]
            x0, x1, y0, y1 = max(int(min(xs)), 0), min(int(max(xs)) + 1, W), max(int(min(ys)), 0), min(int(max(ys)) + 1, H)
            if x0 >= x1 or y0 >= y1: continue
            gx, gy = np.meshgrid(np.arange(x0, x1) + .5, np.arange(y0, y1) + .5)
            d = (P[1][1] - P[2][1]) * (P[0][0] - P[2][0]) + (P[2][0] - P[1][0]) * (P[0][1] - P[2][1])
            if abs(d) < 1e-9: continue
            l0 = ((P[1][1] - P[2][1]) * (gx - P[2][0]) + (P[2][0] - P[1][0]) * (gy - P[2][1])) / d
            l1 = ((P[2][1] - P[0][1]) * (gx - P[2][0]) + (P[0][0] - P[2][0]) * (gy - P[2][1])) / d
            l2 = 1 - l0 - l1; inside = (l0 >= 0) & (l1 >= 0) & (l2 >= 0)
            z = l0 * P[0][2] + l1 * P[1][2] + l2 * P[2][2]
            u = l0 * t[3][0] + l1 * t[4][0] + l2 * t[5][0]; v = l0 * t[3][1] + l1 * t[4][1] + l2 * t[5][1]
            if wrap == "repeat": u, v = u % 1, v % 1
            px = np.clip((u * tw).astype(int), 0, tw - 1); py = np.clip(((1 - v) * th).astype(int), 0, th - 1)
            col = T[py, px] * shade
            sub = zb[y0:y1, x0:x1]; msk = inside & (z < sub)
            sub[msk] = z[msk]; img[y0:y1, x0:x1][msk] = col[msk].astype(np.uint8)
    return Image.fromarray(img)

ROOFFOR = {"semi": ("gabled", (10.6, 8.6)), "terrace": ("gabled", (15.6, 7.6)), "flats": ("hipped", (20.6, 12.6))}
tiles = []
for name, T in TYPES.items():
    parts = [(rendered[(name, 0)], atlases[name], "clamp", np.zeros(3), np.ones(3))]
    if name in ROOFFOR:
        k, (fw, fd) = ROOFFOR[name]; tile, gable = roofs[(k, 0)]
        sc = np.array([fw / RW, 1.0 if k == "gabled" else 1.0, fd / RD]); off = np.array([0, sum(T["rows"]), 0])
        parts.append((tile, roof_tex, "repeat", off, sc)); parts.append((gable, Image.new("RGB", (8, 8), (184, 120, 98)), "repeat", off, sc))
    tiles.append((name + " LOD0", render(parts)))
    for lod in (1, 2):
        parts = [(rendered[(name, lod)], atlases[name], "clamp", np.zeros(3), np.ones(3))]
        tiles.append((f"{name} LOD{lod}", render(parts, W=520, H=420)))
sheetimg = Image.new("RGB", (3 * 520, len(TYPES) * 420), (255, 255, 255))
for i, (lbl, im) in enumerate(tiles):
    d = ImageDraw.Draw(im); tri = len(rendered[(lbl.split()[0], int(lbl[-1]))].t); d.text((8, 6), f"{lbl}  {tri} tris", fill=(0, 0, 0))
    sheetimg.paste(im, ((i % 3) * 520, (i // 3) * 420))
os.makedirs(os.path.dirname(sheet), exist_ok=True); sheetimg.save(sheet)
# atlas contact sheet next to it
asheet = Image.new("RGB", (len(TYPES) * 512, 512)); [asheet.paste(a.resize((512, 512)), (i * 512, 0)) for i, a in enumerate(atlases.values())]
asheet.save(sheet.replace(".png", "-atlases.png"))
for b in manifest["buildings"] + manifest["roofs"]: print(b["file"], b["triangles"], b["bytes"], b["boundingBoxMetresXYZ"], b["minY"])
