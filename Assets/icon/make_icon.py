#!/usr/bin/env python3 -I
"""T-139 app icon (art-audio). Own work, CC0. Needs Pillow (build tool only).
Usage: python3 -I make_icon.py <outdir>  -> AppIcon.png (light), AppIcon-dark.png, AppIcon-tinted.png (1024, opaque sRGB).
Scene: rear view of the yellow car on the A406 flyover deck, steel W-beam barriers, lighting columns,
blank blue sign gantry (no text), suburban roofs below the deck line. M3 palette from docs/ART_STYLE.md."""
import sys, os
from PIL import Image, ImageDraw, ImageOps
S, K = 1024, 3  # final size, supersample
def hx(h): return tuple(int(h[i:i+2], 16) for i in (1, 3, 5))
def lerp(a, b, t): return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))

def draw(dark):
    P = dict(
        top=hx('#2A3560') if dark else hx('#8FB4DC'), hor=hx('#E58F5E') if dark else hx('#D5DCE2'),
        far=hx('#4A4468') if dark else hx('#9AA7B8'), near=hx('#2E2C48') if dark else hx('#7A4B3A'),
        grass=hx('#2F4A3A') if dark else hx('#6F8A55'), asph=hx('#33353A') if dark else hx('#55575B'),
        kerb=hx('#8E8D8A') if dark else hx('#B9B8B2'), fascia=hx('#5A5C60') if dark else hx('#A9A59C'),
        barrier=hx('#7C8187') if dark else hx('#A9AEB3'), col=hx('#6A7076') if dark else hx('#8C9298'),
        sign=hx('#0B3A7A') if dark else hx('#0B4EA2'), mark=hx('#E8E6DE'))
    W = S * K; im = Image.new('RGB', (W, W)); d = ImageDraw.Draw(im)
    def s(v): return v * K
    def poly(pts, c): d.polygon([(s(x), s(y)) for x, y in pts], fill=c)
    def rect(x0, y0, x1, y1, c, r=0):
        (d.rounded_rectangle if r else d.rectangle)([s(x0), s(y0), s(x1), s(y1)], fill=c, **({'radius': s(r)} if r else {}))
    hy = 500
    for y in range(0, hy * K):
        d.line([(0, y), (W, y)], fill=lerp(P['top'], P['hor'], (y / (hy * K)) ** 1.5))
    if dark:  # low sun glow
        for r in range(260, 0, -10):
            t = 1 - r / 260; c = lerp(P['hor'], hx('#FFB070'), t * 0.6)
            d.ellipse([s(600 - r * 1.6), s(hy - r * .5), s(600 + r * 1.6), s(hy + r * .5)], fill=c)
        rect(0, hy, 1024, 1024, P['grass'])
    else:
        rect(0, hy, 1024, 1024, P['grass'])
    # far and near roofs (houses with gables) below deck line
    for x, w, h in [(30,120,40),(170,100,55),(290,110,35),(700,110,45),(820,100,60),(930,120,38)]:
        poly([(x, hy), (x, hy - h), (x + w / 2, hy - h - 28), (x + w, hy - h), (x + w, hy)], P['far'])
    # deck in perspective, vanishing point
    vx, vy = 560, hy
    def edge(t, side, off=0):  # t 0 horizon .. 1 bottom; side -1/+1
        return (vx + (512 - vx) * t + side * (6 + 560 * t + off), vy + (1100 - vy) * t)
    # fascia (concrete edge below deck) and verge falling away
    for side in (-1, 1):
        a, b = edge(0, side), edge(1, side)
        poly([a, b, (b[0], b[1] + 260), (a[0], a[1] + 4)], P['fascia'])
        poly([a, (a[0], a[1] + 4), (b[0], b[1] + 260), (b[0] + side * 3, b[1] + 260)], P['kerb'])
    poly([edge(0, -1), edge(0, 1), edge(1, 1), edge(1, -1)], P['asph'])
    for side in (-1, 1):  # kerb strip
        poly([edge(0, side), edge(1, side), edge(1, side, -44), edge(0, side, -1)], P['kerb'])
    # lane dashes
    for a, b in [(.03,.07),(.12,.2),(.28,.42),(.52,.74)]:
        def pt(t, sd): return (vx + (512 - vx) * t + sd * (.5 + 9 * t), vy + (1100 - vy) * t)
        poly([pt(a,-1), pt(a,1), pt(b,1), pt(b,-1)], P['mark'])
    # barriers: steel rail band + posts on both edges, lighting columns
    for side in (-1, 1):
        for t0, t1 in [(0, 1)]:
            a, b = edge(t0, side, -50), edge(t1, side, -50)
            poly([(a[0], a[1] - 3), (b[0], b[1] - 130), (b[0], b[1] - 80), (a[0], a[1] - 1)], P['barrier'])
            poly([(a[0], a[1]), (b[0], b[1] - 40), (b[0], b[1]), (a[0], a[1])], P['barrier'])
        for t in (.12, .26, .44, .70):
            x, y = edge(t, side, -50); sc = 0.25 + 1.4 * t
            rect(x - 5 * sc, y - 190 * sc, x + 5 * sc, y, P['col'])
            lx = x - side * 40 * sc
            rect(min(x, lx) - 2 * sc, y - 192 * sc, max(x, lx) + 2 * sc, y - 180 * sc, P['col'])
            rect(lx - 14 * sc, y - 184 * sc, lx + 14 * sc, y - 176 * sc, hx('#FFF1DC'))
    # gantry with blank blue sign far ahead
    gy = hy - 6; rect(500, gy - 120, 512, gy, P['col']); rect(610, gy - 120, 622, gy, P['col']); rect(494, gy - 128, 628, gy - 112, P['col'])
    rect(520, gy - 112, 604, gy - 66, P['sign'], 4)
    # car (rear view), yellow, keeps previous identity
    cx = 512; yb = 905
    def ck(x0, y0, x1, y1, c, r=0): rect(cx + (x0 - 512) * .8, yb + (y0 - yb) * .8 + 20, cx + (x1 - 512) * .8, yb + (y1 - yb) * .8 + 20, c, r * .8)
    d2 = hx('#0B0B10')
    d.ellipse([s(cx - 250), s(yb - 25), s(cx + 250), s(yb + 55)], fill=lerp(P['asph'], d2, .6))
    ck(372, 560, 652, 740, hx('#2C3A54'), 40)
    ck(400, 580, 624, 690, hx('#8FB4DC') if not dark else hx('#4C6C8C'), 24)
    ck(212, 680, 812, 880, hx('#E3B23C') if not dark else hx('#C79A2E'), 60)
    ck(212, 800, 812, 880, hx('#C0902A') if not dark else hx('#9C7522'), 36)
    ck(262, 730, 392, 786, hx('#D62B30'), 14); ck(632, 730, 762, 786, hx('#D62B30'), 14)
    ck(442, 810, 582, 850, hx('#3C4050'), 8)
    ck(182, 840, 272, 910, d2, 22); ck(752, 840, 842, 910, d2, 22)
    return im.resize((S, S), Image.LANCZOS)

def tinted(im):  # greyscale, high contrast, dark ground; iOS applies the tint
    g = ImageOps.autocontrast(ImageOps.grayscale(im), cutoff=1)
    return Image.merge('RGB', (g, g, g))

if __name__ == '__main__':
    out = sys.argv[1]; os.makedirs(out, exist_ok=True)
    l, dk = draw(False), draw(True)
    l.save(f'{out}/AppIcon.png'); dk.save(f'{out}/AppIcon-dark.png'); tinted(dk).save(f'{out}/AppIcon-tinted.png')
