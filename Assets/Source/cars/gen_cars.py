# Procedural car generator (T-123). Own work, CC0 dedicated. No third-party input, no network, no real-car likeness.
# Run: python3 -I Assets/Source/cars/gen_cars.py <resources_dir> <workdir> <contact_sheet.png>
# Needs: Pillow, numpy, macOS `usdzip`. Writes the 6 legacy names into <resources_dir> and the 4 new cars into <resources_dir>/Vehicles.
# Conventions: Y up, 1 unit = 1 m, pivot at ground centre (x=0, z=bbox centre, y=0 = tyre bottoms), the car FACES -Z
# (VehicleSync moves a vehicle along -Z at yaw 0), left of the driver is -X. Bounding box = the size in data/tuning.
# Nodes: Root/body (meshes: paint, paint2, glass, trim, lamp_head, lamp_tail, lamp_indicator, lamp_sign),
#        Root/wheel_fl|fr|rl|rr (Xform at the wheel centre, spin about X; meshes: tyre, rim, trim).
# Materials: flat colours (sRGB values written as-is, the same convention as the T-027 placeholders so MaterialMerge
# and the existing look agree): paint/paint2 clear-coat (roughness .25), glass (.05), lamp_* emissive.
import sys, os, math, json, shutil, subprocess
import numpy as np
from PIL import Image, ImageDraw

out, work, sheet = (os.path.abspath(a) for a in sys.argv[1:4])
os.makedirs(os.path.join(out, "Vehicles"), exist_ok=True); os.makedirs(work, exist_ok=True)

def hexc(h): return tuple(round(int(h[i:i+2], 16) / 255, 3) for i in (1, 3, 5))
GLASS, TRIM, TYRE, RIM = "#1B2A36", "#2A2B2E", "#1C1D1F", "#C4C7CB"

# ------------------------------------------------------------------ geometry helpers
class Part:
    def __init__(s, name, origin=(0, 0, 0)): s.name, s.origin, s.tris = name, origin, []   # tris: (mat, p0, p1, p2)
    def add(s, tris): s.tris += tris

def nrm(a, b, c):
    n = np.cross(np.subtract(b, a), np.subtract(c, a)); l = np.linalg.norm(n); return n / l if l > 1e-12 else n

def orient(tris, centre=None):
    """Flip all triangles of one closed-ish solid so normals point away from its centre."""
    if not tris: return tris
    P = np.array([[*t[1], *t[2], *t[3]] for t in tris]).reshape(-1, 3)
    c = P.mean(0) if centre is None else np.array(centre)
    score = 0.0
    for m, a, b, d in tris:
        n = np.cross(np.subtract(b, a), np.subtract(d, a)); score += float(n @ ((np.array(a) + b + d) / 3 - c))
    return [(m, a, d, b) for m, a, b, d in tris] if score < 0 else tris

def loft(rings, colour, closed=True, cap0=None, cap1=None, strip=False):
    """rings: list of equal-length point lists. colour(centroid, normal) -> material name, called with the OUTWARD normal.
    Caps are material names, callables (centroid, normal) or None."""
    T = []; n = len(rings[0])
    def ok(t): return np.linalg.norm(np.cross(np.subtract(t[1], t[0]), np.subtract(t[2], t[0]))) > 1e-9
    def q(a, b, c, d):
        for t in ((a, b, c), (a, c, d)):
            if ok(t): T.append((None, *t))
    for s in range(len(rings) - 1):
        for i in range(n if closed else n - 1):
            j = (i + 1) % n
            q(rings[s][i], rings[s][j], rings[s+1][j], rings[s+1][i])
    T = orient(T)
    for k, (ring, cap) in enumerate(((rings[0], cap0), (rings[-1], cap1))):
        if cap is None: continue
        c = np.mean(ring, 0); other = np.mean(rings[1] if k == 0 else rings[-2], 0); out_dir = c - other
        if strip:   # horizontal strips between mirrored left/right points: clean colour bands on flat end faces
            m = n // 2; tl = []
            for i in range(m - 1):
                a_, b_, c_, d_ = ring[i], ring[i+1], ring[n-2-i], ring[n-1-i]
                tl += [(a_, b_, c_), (a_, c_, d_)]
        else:
            tl = [(c, ring[i], ring[(i+1) % n]) for i in range(n if closed else n - 1)]
        for t in tl:
            if not ok(t): continue
            if float(nrm(*t) @ out_dir) < 0: t = (t[0], t[2], t[1])
            T.append((cap, *t))
    res = []
    for m, a, b, c in T:
        nn = nrm(a, b, c); cen = np.mean((a, b, c), 0)
        if m is None: m = colour(cen, nn)
        elif not isinstance(m, str): m = m(cen, nn)
        res.append((m, a, b, c))
    return res

def rbox(cx, cy, cz, sx, sy, sz, mat, ch=0.02):
    """Chamfered box centred at (cx,cy,cz); ring is a chamfered rectangle in XY, extruded along Z with chamfered ends."""
    hx, hy, hz = sx/2, sy/2, sz/2; c = min(ch, hx*0.9, hy*0.9, hz*0.9)
    def ring(k):
        a, b = hx - k, hy - k
        return [(cx-a, cy-b+c), (cx-a, cy+b-c), (cx-a+c, cy+b), (cx+a-c, cy+b), (cx+a, cy+b-c), (cx+a, cy-b+c), (cx+a-c, cy-b), (cx-a+c, cy-b)]
    if ch <= 0.0005:
        rs = [[(x, y, cz-hz) for x, y in [(cx-hx, cy-hy), (cx-hx, cy+hy), (cx+hx, cy+hy), (cx+hx, cy-hy)]],
              [(x, y, cz+hz) for x, y in [(cx-hx, cy-hy), (cx-hx, cy+hy), (cx+hx, cy+hy), (cx+hx, cy-hy)]]]
    else:
        rs = [[(x, y, z) for x, y in ring(0)] for z in (cz-hz, cz+hz)]
    return loft(rs, lambda *_: mat, True, mat, mat)

def smooth_interp(keys, xs, k=9, passes=2):
    kx, ky = zip(*keys); dense = np.linspace(0, 1, 400); v = np.interp(dense, kx, ky)
    ker = np.ones(k) / k
    for _ in range(passes):
        pad = np.concatenate([np.full(k, v[0]), v, np.full(k, v[-1])]); v = np.convolve(pad, ker, "same")[k:-k]
    v[0], v[-1] = ky[0], ky[-1]
    return np.interp(xs, dense, v)

def revolve(profile, nseg, mat, xs=1.0, centre=(0, 0, 0), closed=True):
    """Revolve (r, x) profile about the X axis. x is multiplied by xs (mirror)."""
    rings = []
    for r, x in profile:
        rings.append([(x * xs + centre[0], centre[1] + r*math.cos(2*math.pi*i/nseg), centre[2] + r*math.sin(2*math.pi*i/nseg)) for i in range(nseg)])
    T = loft(rings, lambda *_: mat, True, None, None)
    if closed:  # close the profile loop (last ring to first)
        T += loft([rings[-1], rings[0]], lambda *_: mat, True, None, None)
    return T

def make_wheel(R, w, xs, nseg=12):
    """Local frame: origin at the wheel centre, axle along X, +x*xs outwards."""
    tyre = [(R*0.60, -w/2), (R*0.84, -w/2), (R*0.96, -w*0.42), (R, -w*0.25), (R, w*0.25), (R*0.96, w*0.42), (R*0.84, w/2), (R*0.60, w/2)]
    T = []
    # build the tyre as one closed solid so orient() sees the whole torus
    rings = [[(x*xs, r*math.cos(2*math.pi*i/nseg), r*math.sin(2*math.pi*i/nseg)) for i in range(nseg)] for r, x in tyre]
    t = loft(rings + [rings[0]], lambda *_: "tyre", True)
    T += [("tyre", a, b, c) for _, a, b, c in t]
    xo = w/2 * xs
    # dark brake disc / dish, silver lip ring, 5 spokes and a hub cap
    T += orient(revolve([(0.0, w*0.22), (R*0.62, w*0.22)], nseg, "trim", xs, closed=False) , (0, 0, 0)) if False else []
    disc = [(0, 0, 0)]
    for i in range(nseg):
        a0, a1 = 2*math.pi*i/nseg, 2*math.pi*(i+1)/nseg
        p0 = (xo*0.86, R*0.62*math.cos(a0), R*0.62*math.sin(a0)); p1 = (xo*0.86, R*0.62*math.cos(a1), R*0.62*math.sin(a1))
        c = (xo*0.86, 0, 0); tri = (c, p0, p1)
        T.append(("trim", *(tri if np.sign(xs) * nrm(*tri)[0] > 0 else (c, p1, p0))))
    ringp = [(R*0.50, xo*0.9), (R*0.62, xo*0.96), (R*0.62, xo)]
    rr = [[(x, r*math.cos(2*math.pi*i/nseg), r*math.sin(2*math.pi*i/nseg)) for i in range(nseg)] for r, x in [(R*0.50, xo*0.98), (R*0.62, xo*0.98), (R*0.62, xo*1.0)]]
    lip = loft([[(xo*1.0, R*0.62*math.cos(2*math.pi*i/nseg), R*0.62*math.sin(2*math.pi*i/nseg)) for i in range(nseg)],
                [(xo*1.0, R*0.50*math.cos(2*math.pi*i/nseg), R*0.50*math.sin(2*math.pi*i/nseg)) for i in range(nseg)]], lambda *_: "rim", True)
    T += [("rim", a, b, c) if np.sign(xs) * nrm(a, b, c)[0] > 0 else ("rim", a, c, b) for _, a, b, c in lip]
    for k in range(5):
        ang = 2*math.pi*k/5 + 0.3; ca, sa = math.cos(ang), math.sin(ang)
        L = R*0.5; sp = rbox(0, 0, 0, w*0.12, R*0.14, L, "rim", ch=0)
        rot = lambda p: (p[0], p[1]*ca - (p[2]) * sa, p[1]*sa + p[2]*ca)
        # place spoke along local Z, rotate about X, push to outer face
        for m, a, b, c in sp:
            f = lambda p: rot((p[0] + xo*0.88, p[1], p[2] + L/2 + R*0.04))
            T.append((m, f(a), f(b), f(c)))
    # hub cap
    hub = [[(xo*1.0 + 0.0, (R*0.16)*math.cos(2*math.pi*i/8), (R*0.16)*math.sin(2*math.pi*i/8)) for i in range(8)],
           [(xo*1.0, (R*0.10)*math.cos(2*math.pi*i/8), (R*0.10)*math.sin(2*math.pi*i/8)) for i in range(8)]]
    h = loft(hub, lambda *_: "rim", True, None, "rim"); T += [("rim", a, b, c) if np.sign(xs) * nrm(a, b, c)[0] > 0 or True else ("rim", a, c, b) for _, a, b, c in h]
    return T

# ------------------------------------------------------------------ vehicle builder
def build(spec):
    L, W, H, R = spec["L"], spec["W"], spec["H"], spec["R"]
    ww = spec.get("wheel_w", 0.22); gc = spec.get("gc", 0.2)
    zf, zr = spec["axles"]                 # wheel centre z: front (negative) and rear (positive), metres from centre
    parts = []; body = Part("body"); parts.append(body)
    Lb = L - 0.07; z0 = -Lb/2
    hwb = W/2
    wheels = {"fl": (-1, zf), "fr": (1, zf), "rl": (-1, zr), "rr": (1, zr)}
    arch_r = R + spec.get("arch_gap", 0.07)

    # ---- stations along z
    zs = set(np.linspace(0, 1, spec.get("nst", 16)).tolist())
    for _, wz in {"f": (0, zf), "r": (0, zr)}.values():
        for f in (-1, -0.8, -0.5, -0.2, 0, 0.2, 0.5, 0.8, 1):
            zs.add((wz + f*arch_r - z0) / Lb)
    for f in spec.get("extra_st", []): zs.add(f)
    zs = sorted(v for v in zs if 0 <= v <= 1)
    zs = [zs[0]] + [v for a, v in zip(zs, zs[1:]) if v - a > 0.004]
    fr = np.array(zs); zz = z0 + fr * Lb
    ytop = smooth_interp(spec["ytop"], fr, spec.get("k", 7), spec.get("passes", 2))
    hwm = smooth_interp(spec["hw"], fr, 7, 2) * hwb
    ybot = smooth_interp(spec["ybot"], fr, 7, 2) if "ybot" in spec else np.full(len(fr), gc)
    rr_ = spec.get("round", 0.12)
    side_f = spec.get("side_f", [0.15, 0.4, 0.65, 0.85])   # ring side points as fractions of (ytop - ybot) between corners
    rings = []
    for si in range(len(zz)):
        yb, yt, hw, z = float(ybot[si]), float(ytop[si]), float(hwm[si]), float(zz[si])
        r = min(rr_, (yt - yb) * 0.3, hw * 0.5)
        half = []
        for a in (0, 30, 60, 90): half.append((hw - r + r*math.sin(math.radians(a)), yb + r - r*math.cos(math.radians(a))))
        for f in side_f: half.append((hw * (1 - spec.get("tumble", 0.04) * f), yb + r + f * (yt - yb - 2*r)))
        for a in (0, 30, 60, 90): half.append((hw - r + r*math.cos(math.radians(a)), yt - r + r*math.sin(math.radians(a))))
        # order: bottom inner -> up the +x side -> top inner; ring = left side reversed + right side
        right = [(x, y) for x, y in half]; left = [(-x, y) for x, y in reversed(half)]
        ring = [(x, y, z) for x, y in left + right]
        # wheel arch cut: push low side points inwards
        npt = len(half)
        for side, idxs in ((-1, range(0, npt)), (1, range(npt, 2*npt))):
            for wzname, (sgn, wz) in (("f", (0, zf)), ("r", (0, zr))):
                dz = z - wz
                if abs(dz) <= arch_r + 1e-6:
                    ya = R + math.sqrt(max(arch_r**2 - dz**2, 0.0))
                    cand = [k for k in idxs if abs(ring[k][0]) > hw*0.5 and ring[k][1] < ya and ring[k][1] > yb + 0.001 or (abs(ring[k][0]) > hw*0.5 and ring[k][1] <= yb + r and ring[k][1] < ya)]
                    cand = [k for k in idxs if abs(ring[k][0]) > hw*0.5 and ring[k][1] < ya]
                    for k in cand:
                        x, y, zk = ring[k]; ring[k] = (math.copysign(min(abs(x), hw - spec.get("arch_in", 0.26)), x), y, zk)
                    if cand:
                        top = max(cand, key=lambda k: ring[k][1]); nxt = [k for k in idxs if ring[k][1] > ring[top][1]]
                        ny = min((ring[k][1] for k in nxt), default=yt)
                        if ya < ny - 0.02:
                            x, y, zk = ring[top]; ring[top] = (x, ya, zk)
        rings.append(ring)
    valance = spec.get("valance", 0.16)
    paint = spec.get("body_paint", "paint")
    def body_colour(cen, n):
        if n[1] < -0.55: return "trim"
        yb_here = float(np.interp(cen[2], zz, ybot))
        if cen[1] < yb_here + valance and abs(n[0]) < 0.97 or (cen[1] < yb_here + 0.06): return "trim"
        # arch liner: pushed-in side faces near a wheel
        hw_here = float(np.interp(cen[2], zz, hwm))
        for wz in (zf, zr):
            if abs(cen[2] - wz) < arch_r + 0.02 and cen[1] < R + arch_r and abs(cen[0]) < hw_here - 0.04 and abs(cen[0]) > hw_here*0.5 and cen[1] < R + arch_r - 0.02:
                return "trim"
        return paint
    body.add(loft(rings, body_colour, True, body_colour_cap(paint, valance, ybot, zz), body_colour_cap(paint, valance, ybot, zz), strip=True))

    # ---- cabin (glasshouse)
    cab = spec.get("cabin")
    belt = lambda f: float(np.interp(f, fr, ytop))
    hwf = lambda f: float(np.interp(f, fr, hwm))
    ringf = spec.get("cab_ring", [(-1, 0), (-0.96, 0.5), (-0.86, 0.88), (-0.70, 0.98), (0, 1.0), (0.70, 0.98), (0.86, 0.88), (0.96, 0.5), (1, 0)])
    wcf = spec.get("cab_w", 0.90)
    if cab:
        crings = []; types = []
        for f, hy, wmul, typ in cab:
            b = belt(f) - 0.05; top = b + 0.05 + hy * (spec.get('roofH', H) - b - 0.05); wc = hwf(f) * wcf * wmul
            crings.append([(xf * wc, b + yf * (top - b), z0 + f * Lb) for xf, yf in ringf]); types.append(typ)
        e = len(ringf) - 1
        def seg_colour(si):
            typ = types[si]
            def col(cen, n):
                # edge classification from the normal: top-ish faces = roof/screen, side-ish faces = window
                if typ == "panel": return paint
                if typ == "pillar": return paint
                top = n[1] > 0.55
                sideish = abs(n[0]) > 0.35 and n[1] <= 0.55
                if typ == "screen": return "glass" if (abs(n[1]) > 0.18 or abs(n[2]) > 0.55) and not (abs(cen[0]) > 0.0 and abs(n[0]) > 0.62) else (paint if abs(n[0]) > 0.62 else "glass")
                if typ == "window":
                    if top: return paint
                    return paint if (cen[1] > crow_top(cen)) else "glass"
                if typ == "roof": return paint
                if typ == "windowtop": return "glass" if n[1] > 0.55 else "glass"
                return paint
            return col
        def crow_top(cen):   # rail band: top 12 percent of the side is painted roof rail
            return 99.0
        for si in range(len(crings) - 1):
            seg = loft([crings[si], crings[si+1]], seg_colour(si), closed=False)
            body.add(seg)
        if spec.get("cab_cap_end"):
            r_ = crings[-1]; n_ = len(r_); m_ = n_ // 2
            tl = []
            for i in range(m_ - 1): tl += [(r_[i], r_[i+1], r_[n_-2-i]), (r_[i], r_[n_-2-i], r_[n_-1-i])]
            tl.append((r_[m_-1], r_[m_], r_[m_+1]))
            for t in tl:
                if np.linalg.norm(np.cross(np.subtract(t[1], t[0]), np.subtract(t[2], t[0]))) < 1e-9: continue
                if nrm(*t)[2] < 0: t = (t[0], t[2], t[1])
                body.add([(spec.get("cab_cap_mat", paint) if not spec.get("cap_glass") else "glass", *t)])
        # mirrors tucked inside the width limit
        if spec.get("mirrors", True):
            f = cab[0][0] + 0.03; zc = z0 + f * Lb; b = belt(f); hw = hwf(f)
            for s in (-1, 1): body.add(rbox(s * (hw - 0.07), b + 0.14, zc + 0.10, 0.12, 0.09, 0.10, paint, ch=0.015))
    # ---- lamps, grille, bumper trim, extras
    hwn = float(hwm[0]); hwt = float(hwm[-1]); ytn = float(ytop[0]); ytt = float(ytop[-1])
    lz = spec.get("lamp", {"w": 0.34, "h": 0.12, "d": 0.06, "inset": 0.20, "drop": 0.15})
    for s in (-1, 1):
        body.add(rbox(s * (hwn - lz["inset"] - lz["w"]/2 + 0.04), ytn - lz["drop"], z0 - lz["d"]/2 + 0.02 - 0.0, lz["w"], lz["h"], lz["d"] + 0.04, "lamp_head", ch=0.02))
        tl = spec.get("tail", lz)
        body.add(rbox(s * (hwt - tl["inset"] - tl["w"]/2 + 0.04), ytt - tl["drop"], -z0 + tl["d"]/2 - 0.02, tl["w"], tl["h"], tl["d"] + 0.04, "lamp_tail", ch=0.02))
        ind = spec.get("ind", 0.09)
        body.add(rbox(s * (hwn - ind/2 - 0.03), float(ybot[0]) + 0.28, z0 - 0.015, ind*1.6, ind*0.7, 0.05, "lamp_indicator", ch=0.01))
        body.add(rbox(s * (hwt - ind/2 - 0.03), float(ybot[-1]) + 0.28, -z0 + 0.015, ind*1.6, ind*0.7, 0.05, "lamp_indicator", ch=0.01))
    # grille slot (fictional: plain horizontal slot) and rear plate-height trim bar
    gw = spec.get("grille", 0.55)
    body.add(rbox(0, ytn - 0.17, z0 - 0.005, hwn * gw, 0.10, 0.05, "trim", ch=0.012))
    body.add(rbox(0, ytt - 0.14, -z0 + 0.005, hwt * 0.5, 0.06, 0.05, "trim", ch=0.01))
    for fn in spec.get("extras", []): fn(body, locals())
    # wheels
    for nm, (sgn, wz) in wheels.items():
        wp = Part("wheel_" + nm, (sgn * (hwb - ww/2 - spec.get("wheel_in", 0.03)), R, wz))
        wp.add(make_wheel(R, ww, sgn))
        parts.append(wp)
    return parts

def body_colour_cap(paint, valance, ybot, zz):
    def f(cen, n=None):
        yb = float(np.interp(cen[2], zz, ybot))
        return "trim" if cen[1] < yb + valance else paint
    return f

# ------------------------------------------------------------------ box vehicles (lorry, bus): region-coloured lofts
def box_ring(hw, yb, yt, r, ys):
    half = []
    for a in (0, 30, 60, 90): half.append((hw - r + r*math.sin(math.radians(a)), yb + r - r*math.cos(math.radians(a))))
    for y in ys: half.append((hw, y))
    for a in (0, 30, 60, 90): half.append((hw - r + r*math.cos(math.radians(a)), yt - r + r*math.sin(math.radians(a))))
    return half

def box_loft(zlist, hw, yb, yt, r, ys, colour, bevel=0.08, cap_mat=None):
    """Rounded box. zlist = sorted z stations; first and last get a bevel (inset) station."""
    zs = [zlist[0]] + [zlist[0] + bevel*0.35] + list(zlist[1:-1]) + [zlist[-1] - bevel*0.35, zlist[-1]]
    rings = []
    for i, z in enumerate(zs):
        k = bevel if i in (0, len(zs) - 1) else (bevel*0.2 if i in (1, len(zs) - 2) else 0.0)
        half = box_ring(hw - k, yb + k, yt - k, r, ys)
        right = half; left = [(-x, y) for x, y in reversed(half)]
        rings.append([(x, y, z) for x, y in left + right])
    return loft(rings, colour, True, cap_mat or colour, cap_mat or colour, strip=True)

# ------------------------------------------------------------------ USD writer + contact sheet data
MATS = {  # name: (diffuse, roughness, metallic, emissive, extra)
    "glass": (hexc(GLASS), 0.05, 0.5, None), "trim": (hexc(TRIM), 0.7, 0.0, None), "tyre": (hexc(TYRE), 0.9, 0.0, None),
    "rim": (hexc(RIM), 0.3, 0.9, None),
    "lamp_head": ((0.97, 0.95, 0.85), 0.2, 0.0, (2.4, 2.3, 1.9)), "lamp_tail": ((0.75, 0.04, 0.04), 0.3, 0.0, (2.0, 0.08, 0.06)),
    "lamp_indicator": ((0.95, 0.5, 0.05), 0.3, 0.0, (1.6, 0.7, 0.05)), "lamp_sign": ((0.95, 0.85, 0.5), 0.3, 0.0, (1.8, 1.5, 0.7)),
}

def write_usd(name, parts, paints, dest_dir):
    d = os.path.join(work, name); shutil.rmtree(d, ignore_errors=True); os.makedirs(d)
    used = sorted({m for p in parts for m, *_ in p.tris})
    mats = dict(MATS); mats["paint"] = (hexc(paints[0]), 0.25, 0.35, None)
    if len(paints) > 1: mats["paint2"] = (hexc(paints[1]), 0.25, 0.35, None)
    def mesh_usda(mat, tris, indent):
        # smooth normals: weld by position, average face normals within a 38 degree crease
        key = lambda p: (round(float(p[0]), 4), round(float(p[1]), 4), round(float(p[2]), 4))
        fn = [nrm(a, b, c) for _, a, b, c in tris]; adj = {}
        for ti, (_, a, b, c) in enumerate(tris):
            area = float(np.linalg.norm(np.cross(np.subtract(b, a), np.subtract(c, a))))
            for p in (a, b, c): adj.setdefault(key(p), []).append((ti, area))
        pts, idx, nn = [], [], []
        pmap = {}
        for ti, (_, a, b, c) in enumerate(tris):
            for p in (a, b, c):
                k = key(p)
                if k not in pmap: pmap[k] = len(pts); pts.append(k)
                idx.append(pmap[k])
                acc = np.zeros(3)
                for tj, ar in adj[k]:
                    if float(fn[ti] @ fn[tj]) > math.cos(math.radians(38)): acc += fn[tj] * ar
                l = np.linalg.norm(acc); v = acc / l if l > 0 else fn[ti]
                nn.append((round(float(v[0]), 3), round(float(v[1]), 3), round(float(v[2]), 3)))
        pad = " " * indent
        return (f'{pad}def Mesh "{mat}" (\n{pad}    prepend apiSchemas = ["MaterialBindingAPI"]\n{pad})\n{pad}{{\n'
                f'{pad}    int[] faceVertexCounts = {[3]*len(tris)}\n{pad}    int[] faceVertexIndices = {idx}\n'
                f'{pad}    point3f[] points = {pts}\n{pad}    normal3f[] normals = {nn} (interpolation = "faceVarying")\n'
                f'{pad}    uniform token subdivisionScheme = "none"\n{pad}    rel material:binding = </Root/Materials/{mat}>\n{pad}}}\n')
    s = '#usda 1.0\n(\n    defaultPrim = "Root"\n    metersPerUnit = 1\n    upAxis = "Y"\n)\ndef Xform "Root"\n{\n'
    total = 0
    for p in parts:
        tx, ty, tz = p.origin
        s += f'    def Xform "{p.name}"\n    {{\n        double3 xformOp:translate = ({tx:.4f}, {ty:.4f}, {tz:.4f})\n        uniform token[] xformOpOrder = ["xformOp:translate"]\n'
        for m in sorted({m for m, *_ in p.tris}):
            ts = [t for t in p.tris if t[0] == m]; total += len(ts); s += mesh_usda(m, ts, 8)
        s += "    }\n"
    s += '    def Scope "Materials"\n    {\n'
    for m in used:
        dif, rough, met, emi = mats[m]
        s += f'        def Material "{m}"\n        {{\n            token outputs:surface.connect = </Root/Materials/{m}/Surf.outputs:surface>\n'
        s += f'            def Shader "Surf"\n            {{\n                uniform token info:id = "UsdPreviewSurface"\n'
        s += f'                color3f inputs:diffuseColor = {tuple(dif)}\n                float inputs:roughness = {rough}\n                float inputs:metallic = {met}\n'
        if m.startswith("paint"): s += '                float inputs:clearcoat = 1\n                float inputs:clearcoatRoughness = 0.05\n'
        if emi: s += f'                color3f inputs:emissiveColor = {emi}\n'
        s += '                token outputs:surface\n            }\n        }\n'
    s += '    }\n}\n'
    open(os.path.join(d, name + ".usda"), "w").write(s)
    os.makedirs(dest_dir, exist_ok=True); dst = os.path.join(dest_dir, name + ".usdz")
    if os.path.exists(dst): os.remove(dst)
    subprocess.run(["usdzip", dst, name + ".usda"], check=True, cwd=d, capture_output=True)
    pts = np.array([[v[k] + p.origin[k] for k in range(3)] for p in parts for _, *tri in p.tris for v in tri])
    lo, hi = pts.min(0), pts.max(0)
    return {"file": name + ".usdz", "triangles": total, "materials": len(used), "bbox_min": [round(float(x), 3) for x in lo], "bbox_max": [round(float(x), 3) for x in hi],
            "sizeLWH": [round(float(hi[2]-lo[2]), 2), round(float(hi[0]-lo[0]), 2), round(float(hi[1]-lo[1]), 2)]}

# ------------------------------------------------------------------ the ten vehicles
CARS = {}
def car(name, dest, paints, **spec): CARS[name] = (dest, paints, spec)

# Player hatch "Nippy": short, round, big lamps, two-tone roof via paint2.
car("car_nippy", "", ["#C23B2E"], L=3.9, W=1.75, H=1.5, R=0.30, axles=(-1.18, 1.15), gc=0.19, round=0.15, wheel_w=0.2,
    ytop=[(0, 0.62), (0.05, 0.72), (0.22, 0.80), (0.33, 0.90), (0.85, 0.92), (0.97, 0.88), (1, 0.68)],
    hw=[(0, 0.80), (0.06, 0.93), (0.15, 1.0), (0.9, 1.0), (1, 0.84)], ybot=[(0, 0.30), (0.08, 0.20), (0.92, 0.20), (1, 0.30)],
    cabin=[(0.30, 0.0, 1.0, "screen"), (0.49, 1.0, 0.95, "window"), (0.63, 1.0, 0.95, "pillar"), (0.655, 1.0, 0.95, "window"),
           (0.83, 0.97, 0.93, "screen"), (0.99, 0.12, 1.0, "screen")],
    lamp={"w": 0.36, "h": 0.15, "d": 0.06, "inset": 0.15, "drop": 0.15}, tail={"w": 0.26, "h": 0.17, "d": 0.06, "inset": 0.10, "drop": 0.22}, grille=0.45)

car("traffic_hatchback", "", ["#C9CCD0"], L=4.05, W=1.78, H=1.48, R=0.32, axles=(-1.22, 1.22), gc=0.18, round=0.10, wheel_w=0.21,
    ytop=[(0, 0.60), (0.05, 0.70), (0.25, 0.80), (0.34, 0.92), (0.88, 0.94), (0.98, 0.86), (1, 0.70)],
    hw=[(0, 0.82), (0.06, 0.95), (0.15, 1.0), (0.9, 1.0), (1, 0.88)], ybot=[(0, 0.30), (0.08, 0.19), (0.92, 0.19), (1, 0.30)],
    cabin=[(0.31, 0.0, 1.0, "screen"), (0.50, 1.0, 0.96, "window"), (0.66, 1.0, 0.96, "pillar"), (0.68, 1.0, 0.96, "window"),
           (0.86, 0.96, 0.94, "screen"), (0.995, 0.16, 1.0, "screen")],
    lamp={"w": 0.40, "h": 0.11, "d": 0.06, "inset": 0.12, "drop": 0.14}, tail={"w": 0.30, "h": 0.14, "d": 0.06, "inset": 0.08, "drop": 0.2}, grille=0.6)

car("car_saunter", "Vehicles", ["#2E5FA3"], L=4.7, W=1.82, H=1.45, R=0.33, axles=(-1.42, 1.45), gc=0.17, round=0.13, wheel_w=0.22,
    ytop=[(0, 0.60), (0.05, 0.70), (0.26, 0.80), (0.36, 0.90), (0.68, 0.92), (0.78, 0.94), (0.97, 0.92), (1, 0.78)],
    hw=[(0, 0.82), (0.06, 0.95), (0.15, 1.0), (0.9, 1.0), (1, 0.88)], ybot=[(0, 0.30), (0.08, 0.18), (0.92, 0.18), (1, 0.30)],
    cabin=[(0.31, 0.0, 1.0, "screen"), (0.46, 1.0, 0.96, "window"), (0.545, 1.0, 0.96, "pillar"), (0.565, 1.0, 0.96, "window"),
           (0.66, 0.98, 0.95, "screen"), (0.75, 0.10, 1.0, "screen")],
    lamp={"w": 0.42, "h": 0.10, "d": 0.06, "inset": 0.10, "drop": 0.12}, tail={"w": 0.44, "h": 0.10, "d": 0.06, "inset": 0.08, "drop": 0.12}, grille=0.55)

car("traffic_saloon", "", ["#E8E6E0"], L=4.75, W=1.83, H=1.45, R=0.33, axles=(-1.45, 1.45), gc=0.17, round=0.11, wheel_w=0.22,
    ytop=[(0, 0.62), (0.05, 0.72), (0.26, 0.82), (0.37, 0.91), (0.70, 0.93), (0.80, 0.96), (0.97, 0.93), (1, 0.80)],
    hw=[(0, 0.84), (0.06, 0.96), (0.15, 1.0), (0.9, 1.0), (1, 0.90)], ybot=[(0, 0.30), (0.08, 0.18), (0.92, 0.18), (1, 0.30)],
    cabin=[(0.32, 0.0, 1.0, "screen"), (0.47, 1.0, 0.95, "window"), (0.56, 1.0, 0.95, "pillar"), (0.58, 1.0, 0.95, "window"),
           (0.67, 0.99, 0.95, "screen"), (0.77, 0.08, 1.0, "screen")],
    lamp={"w": 0.46, "h": 0.09, "d": 0.06, "inset": 0.08, "drop": 0.12}, tail={"w": 0.40, "h": 0.12, "d": 0.06, "inset": 0.06, "drop": 0.13}, grille=0.7)

car("traffic_estate", "Vehicles", ["#8C9298"], L=4.85, W=1.83, H=1.5, R=0.33, axles=(-1.45, 1.5), gc=0.17, round=0.11, wheel_w=0.22,
    ytop=[(0, 0.62), (0.05, 0.72), (0.25, 0.82), (0.36, 0.92), (0.90, 0.95), (0.98, 0.92), (1, 0.80)],
    hw=[(0, 0.84), (0.06, 0.96), (0.15, 1.0), (0.9, 1.0), (1, 0.90)], ybot=[(0, 0.30), (0.08, 0.18), (0.92, 0.18), (1, 0.30)],
    cabin=[(0.31, 0.0, 1.0, "screen"), (0.46, 1.0, 0.96, "window"), (0.57, 1.0, 0.96, "pillar"), (0.585, 1.0, 0.96, "window"),
           (0.72, 1.0, 0.96, "window"), (0.745, 1.0, 0.96, "pillar"), (0.76, 1.0, 0.96, "window"),
           (0.93, 0.98, 0.95, "screen"), (0.995, 0.22, 1.0, "screen")],
    lamp={"w": 0.44, "h": 0.10, "d": 0.06, "inset": 0.10, "drop": 0.13}, tail={"w": 0.14, "h": 0.40, "d": 0.06, "inset": 0.03, "drop": 0.30}, grille=0.65)

# Vans: long cargo box behind a short cab; the cargo section reuses the cabin loft with "panel" faces.
car("car_errand", "Vehicles", ["#E3B23C"], L=4.4, W=1.8, H=1.85, R=0.31, axles=(-1.3, 1.3), gc=0.2, round=0.12, wheel_w=0.2, ybot=[(0, 0.32), (0.07, 0.2), (0.93, 0.2), (1, 0.32)],
    ytop=[(0, 0.66), (0.05, 0.76), (0.2, 0.86), (0.28, 0.96), (0.95, 0.98), (1, 0.97)],
    hw=[(0, 0.84), (0.06, 0.96), (0.15, 1.0), (0.93, 1.0), (1, 0.92)],
    cabin=[(0.24, 0.0, 1.0, "screen"), (0.38, 1.0, 0.98, "window"), (0.50, 1.0, 0.98, "pillar"), (0.51, 1.0, 0.98, "panel"), (0.99, 1.0, 0.98, "panel")],
    cab_ring=[(-1, 0), (-0.99, 0.5), (-0.97, 0.9), (-0.90, 1.0), (0, 1.0), (0.90, 1.0), (0.97, 0.9), (0.99, 0.5), (1, 0)], cab_cap_end=True,
    lamp={"w": 0.34, "h": 0.14, "d": 0.06, "inset": 0.12, "drop": 0.15}, tail={"w": 0.12, "h": 0.5, "d": 0.06, "inset": 0.02, "drop": 0.32}, grille=0.5)

car("traffic_van", "", ["#F0EFEA"], L=5.2, W=1.95, H=2.2, R=0.34, axles=(-1.55, 1.6), gc=0.21, round=0.12, wheel_w=0.23, ybot=[(0, 0.34), (0.07, 0.21), (0.93, 0.21), (1, 0.34)],
    ytop=[(0, 0.70), (0.05, 0.80), (0.18, 0.90), (0.26, 1.02), (0.95, 1.04), (1, 1.03)],
    hw=[(0, 0.86), (0.06, 0.96), (0.15, 1.0), (0.93, 1.0), (1, 0.94)],
    cabin=[(0.22, 0.0, 1.0, "screen"), (0.34, 1.0, 0.99, "window"), (0.47, 1.0, 0.99, "pillar"), (0.48, 1.0, 0.99, "panel"), (0.99, 1.0, 0.99, "panel")],
    cab_ring=[(-1, 0), (-0.99, 0.5), (-0.97, 0.9), (-0.90, 1.0), (0, 1.0), (0.90, 1.0), (0.97, 0.9), (0.99, 0.5), (1, 0)], cab_cap_end=True,
    lamp={"w": 0.40, "h": 0.14, "d": 0.06, "inset": 0.10, "drop": 0.16}, tail={"w": 0.12, "h": 0.55, "d": 0.06, "inset": 0.02, "drop": 0.34}, grille=0.55)

# Cab: tall upright body with a roof sign lamp. Fictional: no real taxi silhouette details.
def cab_extras(body, ctx):
    H = ctx["H"]; z0 = ctx["z0"]; Lb = ctx["Lb"]
    body.add(rbox(0, H - 0.075, z0 + 0.43 * Lb, 0.6, 0.15, 0.22, "lamp_sign", ch=0.02))
car("traffic_cab", "Vehicles", ["#2A2B2E"], L=4.85, W=1.94, H=1.78, roofH=1.70, R=0.33, axles=(-1.4, 1.5), gc=0.18, round=0.11, wheel_w=0.22,
    ytop=[(0, 0.64), (0.05, 0.76), (0.2, 0.88), (0.29, 0.96), (0.94, 0.98), (1, 0.84)],
    hw=[(0, 0.86), (0.06, 0.97), (0.15, 1.0), (0.9, 1.0), (1, 0.92)], ybot=[(0, 0.32), (0.08, 0.19), (0.92, 0.19), (1, 0.32)],
    cabin=[(0.27, 0.0, 1.0, "screen"), (0.38, 1.0, 0.96, "window"), (0.52, 1.0, 0.96, "pillar"), (0.535, 1.0, 0.96, "window"),
           (0.90, 1.0, 0.96, "window"), (0.975, 0.62, 0.98, "panel")], cab_w=0.93, cab_cap_end=True, cap_glass=True,
    lamp={"w": 0.36, "h": 0.14, "d": 0.06, "inset": 0.12, "drop": 0.17}, tail={"w": 0.18, "h": 0.28, "d": 0.06, "inset": 0.04, "drop": 0.3}, grille=0.5, extras=[cab_extras])

# ------------------------------------------------------------------ lorry and bus (box lofts)
def wheel_parts(L, W, R, ww, zf, zr, gc_wheel_in=0.03):
    ps = []
    for nm, (s, z) in {"fl": (-1, zf), "fr": (1, zf), "rl": (-1, zr), "rr": (1, zr)}.items():
        p = Part("wheel_" + nm, (s * (W/2 - ww/2 - gc_wheel_in), R, z)); p.add(make_wheel(R, ww, s, 12)); ps.append(p)
    return ps

def build_lorry():
    L, W, H, R = 10.0, 2.55, 3.8, 0.52; z0, z1 = -L/2, L/2
    body = Part("body"); zf, zr = z0 + 1.55, z1 - 1.9
    # chassis: dark slab running the whole length, narrow
    body.add(box_loft([z0 + 0.12, 0, z1 - 0.12], 0.55, 0.50, 1.10, 0.05, [0.8], lambda *_: "trim", bevel=0.04))
    # cab (z0 .. z0+2.3): windows by region
    cz1 = z0 + 2.3; cab_h = 3.05
    def cab_col(cen, n):
        if n[1] < -0.5: return "trim"
        if cen[1] < 0.95: return "trim" if cen[1] < 0.75 else "paint"
        wz = cen[2]
        if n[2] < -0.6 and 1.65 < cen[1] < 2.55: return "glass"        # windscreen
        if abs(n[0]) > 0.6 and 1.75 < cen[1] < 2.6 and z0 + 0.55 < wz < cz1 - 0.15: return "glass"   # side windows
        return "paint"
    body.add(box_loft([z0, z0 + 0.6, z0 + 1.3, z0 + 1.45, cz1 - 0.15, cz1], 1.2, 0.70, cab_h, 0.14, [1.2, 1.75, 2.6], cab_col, bevel=0.12))
    # cargo box
    def box_col(cen, n):
        if n[1] < -0.5: return "trim"
        if cen[1] < 1.35: return "trim"
        return "paint2"
    body.add(box_loft([cz1 + 0.25, cz1 + 1.8, cz1 + 4.0, cz1 + 5.5, z1], 1.27, 1.15, H, 0.12, [1.5, 2.4], box_col, bevel=0.09))
    # mudguards over rear wheels and lamps
    for s in (-1, 1):
        body.add(rbox(s * 1.07, 1.18, zr, 0.34, 0.06, 1.3, "trim", ch=0.02))
        body.add(rbox(s * 0.9, 0.9, z0 + 0.03, 0.40, 0.17, 0.08, "lamp_head", ch=0.02))
        body.add(rbox(s * 1.1, 1.25, z1 - 0.02, 0.22, 0.28, 0.07, "lamp_tail", ch=0.02))
        body.add(rbox(s * 1.02, 1.0, z0 + 0.03, 0.18, 0.11, 0.08, "lamp_indicator", ch=0.01))
        body.add(rbox(s * 1.12, 2.3, cz1 - 1.9, 0.14, 0.32, 0.16, "trim", ch=0.02))   # mirrors in-width
    body.add(rbox(0, 0.85, z0 + 0.03, 1.7, 0.2, 0.1, "trim", ch=0.03))                 # front bumper
    body.add(rbox(0, 1.1, z1 - 0.05, 2.3, 0.18, 0.1, "trim", ch=0.03))                 # rear bumper bar
    return [body] + wheel_parts(L, W, R, 0.32, zf, zr, 0.02)

def build_bus():
    L, W, H, R = 10.9, 2.55, 4.4, 0.5; z0, z1 = -L/2 + 0.04, L/2 - 0.04
    body = Part("body"); zf, zr = -L/2 + 1.7, L/2 - 2.5
    win = []; z = z0 + 1.1
    while z + 1.05 < z1 - 0.6: win.append((z, z + 1.05)); z += 1.2
    def inwin(zv): return any(a <= zv <= b for a, b in win)
    def col(cen, n):
        if n[1] < -0.5: return "trim"
        y, zv = cen[1], cen[2]
        if y < 0.7: return "trim"
        sidey = abs(n[0]) > 0.6
        lower = 1.2 < y < 2.0; upper = 2.95 < y < 4.0
        if sidey and (lower or upper) and inwin(zv): return "glass"
        if n[2] < -0.6 and (lower or upper) and abs(cen[0]) < 1.1: return "glass"          # front screens
        if n[2] > 0.6 and upper and abs(cen[0]) < 1.1: return "glass"                       # rear upper window
        if 2.05 < y < 2.35 and sidey: return "paint2"                                       # cream band between decks
        return "paint"
    stations = [z0]
    for a, b in win: stations += [a, b]
    stations.append(z1)
    stations = sorted(set(round(v, 3) for v in stations))
    # arch-ish: wheel wells are shown by dark discs flush on the sides
    body.add(box_loft(stations, 1.2, 0.45, H, 0.16, [1.2, 2.0, 2.4, 2.95, 4.0], col, bevel=0.14))
    for s in (-1, 1):
        for wz in (zf, zr):
            body.add(rbox(s * 1.2, 0.58, wz, 0.04, 0.96, 1.2, "trim", ch=0.015))
        body.add(rbox(s * 0.85, 0.82, z0 + 0.02, 0.42, 0.2, 0.08, "lamp_head", ch=0.02))
        body.add(rbox(s * 1.0, 1.0, z1 - 0.02, 0.2, 0.36, 0.07, "lamp_tail", ch=0.02))
        body.add(rbox(s * 1.1, 0.82, z0 + 0.02, 0.14, 0.1, 0.07, "lamp_indicator", ch=0.01))
    body.add(rbox(0, 0.6, z0 + 0.03, 2.0, 0.2, 0.1, "trim", ch=0.03)); body.add(rbox(0, 0.6, z1 - 0.03, 2.0, 0.2, 0.1, "trim", ch=0.03))
    body.add(rbox(0, 4.35, z0 + 0.4, 1.4, 0.1, 0.05, "lamp_sign", ch=0.015) if False else [])
    return [body] + wheel_parts(L, W, R, 0.30, zf, zr, 0.0)

# ------------------------------------------------------------------ render a contact sheet (own software rasteriser)
def render(parts, paints, label, W=560, H=360, az=float(os.environ.get("CAR_AZ", -38))):
    cols = dict(MATS); cols["paint"] = (hexc(paints[0]), 0, 0, None)
    if len(paints) > 1: cols["paint2"] = (hexc(paints[1]), 0, 0, None)
    img = Image.new("RGB", (W*2, H*2), (213, 220, 226)); dr = ImageDraw.Draw(img)
    tris = []
    for p in parts:
        for m, a, b, c in p.tris: tris.append((m, tuple(np.add(a, p.origin)), tuple(np.add(b, p.origin)), tuple(np.add(c, p.origin))))
    P = np.array([v for t in tris for v in t[1:]]); lo, hi = P.min(0), P.max(0); ctr = (lo + hi) / 2; ext = float(hi[2] - lo[2])
    a_, e_ = math.radians(az), math.radians(20); ca, sa, ce, se = math.cos(a_), math.sin(a_), math.cos(e_), math.sin(e_)
    def proj(p):
        x, y, z = np.subtract(p, ctr); x2, z2 = x*ca - z*sa, x*sa + z*ca
        return x2, y*ce + z2*se, z2*ce - y*se
    sc = (W*2) * 0.72 / max(ext * 0.95, (hi[1] - lo[1]) * 2.6)
    light = np.array([0.5, 0.85, -0.45]); light /= np.linalg.norm(light)
    o = proj((0, 0, 0)); dvec = np.array([proj((1e-3*k[0], 1e-3*k[1], 1e-3*k[2]))[2] - o[2] for k in np.eye(3)]) * 1000; dvec /= np.linalg.norm(dvec)
    polys = []
    # ground shadow
    for m, a, b, c in tris:
        Q = [proj(v) for v in (a, b, c)]
        area = (Q[1][0]-Q[0][0])*(Q[2][1]-Q[0][1]) - (Q[2][0]-Q[0][0])*(Q[1][1]-Q[0][1])
        n = nrm(a, b, c)
        if float(n @ dvec) >= 0: continue          # back-facing
        sh = 0.42 + 0.58 * max(0.0, float(n @ light))
        d = sum(q[2] for q in Q) / 3; polys.append((d, Q, m, sh, n))
    cx, cy = W, H * 1.22
    gx = [proj((x, 0, z)) for x in (lo[0]-0.5, hi[0]+0.5) for z in (lo[2]-0.5, hi[2]+0.5)]
    dr.polygon([(cx + gx[i][0]*sc, cy - gx[i][1]*sc) for i in (0, 1, 3, 2)], fill=(168, 172, 176))
    for d, Q, m, sh, n in sorted(polys, key=lambda q: -q[0]):
        dif, rough, met, emi = cols[m]
        base = np.array(emi if emi else dif, float); base = np.clip(base, 0, 1)
        if m == "glass": sh = 0.55 + 0.45 * max(0.0, float(n[1])) + 0.2 * max(0.0, float(n @ light))   # sky sheen
        spec = (0.35 * max(0.0, float(n @ light))**6) if m.startswith("paint") else 0
        rgb = tuple(int(min(255, 255 * (base[k] * (1 if emi else sh) + spec))) for k in range(3))
        dr.polygon([(cx + q[0]*sc, cy - q[1]*sc) for q in Q], fill=rgb)
    img = img.resize((W, H), Image.LANCZOS); ImageDraw.Draw(img).text((8, 6), label, fill=(0, 0, 0)); return img

# ------------------------------------------------------------------ main
results = {}; sheet_items = []
for name, (dest, paints, spec) in CARS.items():
    parts = build(spec); results[name] = (dest, paints, parts)
results["traffic_lorry"] = ("", ["#C23B2E", "#E8E6E0"], build_lorry())
results["traffic_bus"] = ("", ["#C23B2E", "#E8E6E0"], build_bus())
order = ["car_nippy", "car_saunter", "car_errand", "traffic_hatchback", "traffic_saloon", "traffic_estate", "traffic_van", "traffic_cab", "traffic_lorry", "traffic_bus"]
info = []
for name in order:
    dest, paints, parts = results[name]
    r = write_usd(name, parts, paints, os.path.join(out, dest) if dest else out); info.append(r)
    print(name, r["triangles"], "tris", r["sizeLWH"], "min", r["bbox_min"], "mats", r["materials"])
    sheet_items.append((name, parts, paints, r["triangles"]))
cols_n = 2; rows_n = math.ceil(len(sheet_items) / cols_n); Wc, Hc = 560, 360
img = Image.new("RGB", (cols_n * Wc, rows_n * Hc), (255, 255, 255))
for i, (n, parts, paints, tr) in enumerate(sheet_items):
    img.paste(render(parts, paints, f"{n}  {tr} tris"), ((i % cols_n) * Wc, (i // cols_n) * Hc))
os.makedirs(os.path.dirname(sheet), exist_ok=True); img.save(sheet)
json.dump(info, open(os.path.join(work, "cars_info.json"), "w"), indent=1)
