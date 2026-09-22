#!/usr/bin/env python3
"""Generates Sources/Morgan/Sprite/Characters.swift and BodyParts.swift.

Rig v2 — heroic proportions. Everything is rasterised from shape primitives straight into SPRITE coordinates
(80 wide × 96 tall, feet on row 95). The head layer is 80×36 (skull + neck; per-hero `top` offset moves the whole
figure down for shorter heroes), the body layer is 80×60 (rows 36…95). Bodies are per hero (physique), the standing
body is an arm-less core; arms/hands/props are separate pixel lists so poses compose without erasing anything.
Run: python3 scripts/gen_characters.py
"""
import math, os

SW, SH = 80, 96           # sprite
HEAD_H, BODY_H, BODY_Y = 36, 60, 36
CX = 40.0                 # body centre line

# ---------------------------------------------------------------- primitives
def new(w=SW, h=SH): return [['.'] * w for _ in range(h)]
def ok(g, r, c, only): return 0 <= r < len(g) and 0 <= c < len(g[0]) and (only is None or g[r][c] in only)
def _i(v): return int(math.floor(v))
def put(g, r, c, ch):
    r, c = int(r), int(c)
    if 0 <= r < len(g) and 0 <= c < len(g[0]): g[r][c] = ch

def ellipse(g, cx, cy, rx, ry, ch, only=None):
    for r in range(max(0, int(cy - ry) - 1), min(len(g), int(cy + ry) + 2)):
        for c in range(max(0, int(cx - rx) - 1), min(len(g[0]), int(cx + rx) + 2)):
            if ((c + .5 - cx) / rx) ** 2 + ((r + .5 - cy) / ry) ** 2 <= 1 and ok(g, r, c, only): g[r][c] = ch
def ring(g, cx, cy, rx, ry, ch, t=1, only=None):
    for r in range(max(0, int(cy - ry) - 1), min(len(g), int(cy + ry) + 2)):
        for c in range(max(0, int(cx - rx) - 1), min(len(g[0]), int(cx + rx) + 2)):
            d = ((c + .5 - cx) / rx) ** 2 + ((r + .5 - cy) / ry) ** 2
            di = ((c + .5 - cx) / (rx - t)) ** 2 + ((r + .5 - cy) / (ry - t)) ** 2
            if d <= 1 and di > 1 and ok(g, r, c, only): g[r][c] = ch
def inside(pts, x, y):
    n = len(pts); res = False; j = n - 1
    for i in range(n):
        xi, yi = pts[i]; xj, yj = pts[j]
        if ((yi > y) != (yj > y)) and (x < (xj - xi) * (y - yi) / (yj - yi + 1e-12) + xi): res = not res
        j = i
    return res
def polygon(g, pts, ch, only=None):
    xs = [p[0] for p in pts]; ys = [p[1] for p in pts]
    for r in range(max(0, int(min(ys)) - 1), min(len(g), int(max(ys)) + 2)):
        for c in range(max(0, int(min(xs)) - 1), min(len(g[0]), int(max(xs)) + 2)):
            if inside(pts, c + .5, r + .5) and ok(g, r, c, only): g[r][c] = ch
def seg_dist(px, py, x0, y0, x1, y1):
    dx, dy = x1 - x0, y1 - y0
    if dx == dy == 0: return math.hypot(px - x0, py - y0)
    t = max(0, min(1, ((px - x0) * dx + (py - y0) * dy) / (dx * dx + dy * dy)))
    return math.hypot(px - (x0 + t * dx), py - (y0 + t * dy))
def tline(g, p0, p1, ch, t=1.0, only=None):
    x0, y0 = p0; x1, y1 = p1
    for r in range(max(0, int(min(y0, y1) - t) - 1), min(len(g), int(max(y0, y1) + t) + 2)):
        for c in range(max(0, int(min(x0, x1) - t) - 1), min(len(g[0]), int(max(x0, x1) + t) + 2)):
            if seg_dist(c + .5, r + .5, x0, y0, x1, y1) <= t / 2 and ok(g, r, c, only): g[r][c] = ch
def limb(g, p0, p1, w0, w1, ch, only=None):
    """Tapered limb segment: width w0 at p0 → w1 at p1, round ends."""
    x0, y0 = p0; x1, y1 = p1
    L = math.hypot(x1 - x0, y1 - y0) or 1
    wmax = max(w0, w1)
    for r in range(max(0, int(min(y0, y1) - wmax) - 1), min(len(g), int(max(y0, y1) + wmax) + 2)):
        for c in range(max(0, int(min(x0, x1) - wmax) - 1), min(len(g[0]), int(max(x0, x1) + wmax) + 2)):
            px, py = c + .5, r + .5
            t = max(0, min(1, ((px - x0) * (x1 - x0) + (py - y0) * (y1 - y0)) / (L * L)))
            w = w0 + (w1 - w0) * t
            if seg_dist(px, py, x0, y0, x1, y1) <= w / 2 and ok(g, r, c, only): g[r][c] = ch
def rect(g, x0, y0, x1, y1, ch, only=None):
    for r in range(_i(y0), _i(y1) + 1):
        for c in range(_i(x0), _i(x1) + 1):
            if ok(g, r, c, only): g[r][c] = ch
def rrect(g, x0, y0, x1, y1, rad, ch, only=None):
    for r in range(_i(y0), _i(y1) + 1):
        for c in range(_i(x0), _i(x1) + 1):
            x, y = c + .5, r + .5
            cx = min(max(x, x0 + rad), x1 + 1 - rad); cy = min(max(y, y0 + rad), y1 + 1 - rad)
            if math.hypot(x - cx, y - cy) <= rad and ok(g, r, c, only): g[r][c] = ch
def outline(g, oc='o', skip=''):
    cells = [(r, c) for r in range(len(g)) for c in range(len(g[0])) if g[r][c] != '.' and g[r][c] not in skip]
    for r, c in cells:
        for dr, dc in ((1, 0), (-1, 0), (0, 1), (0, -1)):
            if 0 <= r + dr < len(g) and 0 <= c + dc < len(g[0]) and g[r + dr][c + dc] == '.': g[r + dr][c + dc] = oc
def inner_edge(g, region, oc):
    marks = []
    for r in range(len(g)):
        for c in range(len(g[0])):
            if g[r][c] in region:
                for dr, dc in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    rr, cc = r + dr, c + dc
                    if 0 <= rr < len(g) and 0 <= cc < len(g[0]) and g[rr][cc] not in region: marks.append((r, c)); break
    for r, c in marks: g[r][c] = oc
def region_outline(g, region, oc, only):
    marks = []
    for r in range(len(g)):
        for c in range(len(g[0])):
            if g[r][c] in only:
                for dr, dc in ((1, 0), (-1, 0), (0, 1), (0, -1)):
                    rr, cc = r + dr, c + dc
                    if 0 <= rr < len(g) and 0 <= cc < len(g[0]) and g[rr][cc] in region: marks.append((r, c)); break
    for r, c in marks: g[r][c] = oc
def recolor(g, frm, to, pred):
    for r in range(len(g)):
        for c in range(len(g[0])):
            if g[r][c] in frm and pred(c, r): g[r][c] = to
def diff(before, after):
    return [(r, c) for r in range(len(after)) for c in range(len(after[0])) if before[r][c] != after[r][c]]
def copy(g): return [row[:] for row in g]
def rows(g): return [''.join(r) for r in g]
def px(g): return [(r, c, g[r][c]) for r in range(len(g)) for c in range(len(g[0])) if g[r][c] != '.']
def mirror_px(p): return [(r, SW - 1 - c, ch) for r, c, ch in p]
def sub(g, y0, h): return [row[:] for row in g[y0:y0 + h]]
def overlay(dst, p):
    for r, c, ch in p: put(dst, r, c, ch)

# ---------------------------------------------------------------- physiques
# top: head top row (taller hero = smaller). Widths in px. T: torso length (shoulder line → hips).
PHYS = {
    'rogers': dict(top=2,  shoulder=46, chest=42, waist=28, hip=32, T=27, upper=11, fore=9,  fist=10, thigh=13, calf=11, boot=13, neck=10),
    'stark':  dict(top=3,  shoulder=48, chest=44, waist=32, hip=34, T=27, upper=12, fore=11, fist=11, thigh=14, calf=12, boot=14, neck=10, armour=True),
    'parker': dict(top=6,  shoulder=38, chest=32, waist=22, hip=26, T=24, upper=8,  fore=7,  fist=8,  thigh=10, calf=8,  boot=10, neck=8),
    'logan':  dict(top=10, shoulder=52, chest=48, waist=34, hip=34, T=24, upper=14, fore=12, fist=12, thigh=15, calf=13, boot=14, neck=12),
}
def shoulder_y(P): return BODY_Y + P['top']              # sprite row of the shoulder line
def hip_y(P): return shoulder_y(P) + P['T']

# ---------------------------------------------------------------- heads (80×36, sprite rows 0…35 before `top` offset)
FACE = dict(skull=(40, 15, 12.5, 13.5), chin=30, brow=11, eye=13, nose=(16, 21), mouth=24)

def skull(g, ch, cx=40.0):
    ellipse(g, cx, 15, 12.5, 13.5, ch)
    polygon(g, [(cx - 11.5, 15), (cx + 11.5, 15), (cx + 10, 24), (cx + 5, 30), (cx - 5, 30), (cx - 10, 24)], ch)
def neck(g, ch, w=10, cx=40.0):
    rect(g, cx - w / 2, 27, cx + w / 2 - 1, 35, ch)
    tline(g, (cx - w / 2 + 1, 28), (cx - w / 2 + 1, 34), 'K' if ch == 'k' else 'P', 1.0, only=ch)
def ears(g, ch, cx=40.0):
    for sx in (-1, 1):
        ellipse(g, cx + sx * 12.6, 17.5, 2.0, 3.2, ch); ellipse(g, cx + sx * 12.9, 17.5, 1.0, 1.6, 'K', only=ch)
def face_shading(g, cx=40.0):
    # thin shadow along the right jaw and under the chin; nothing on the cheeks
    recolor(g, 'k', 'K', lambda c, r: (c >= cx + 10.5 and 16 <= r <= 27) or (r >= 28 and abs(c + .5 - cx) < 7))
    tline(g, (cx - 2.5, 26.5), (cx + 2.5, 26.5), 'K', 1.0, only='k')              # under-lip shadow
def eyes(g, cx=40.0, iris='e', whites='w', lid='o'):
    for sx in (-1, 1):
        ex = cx + sx * 5.5
        ellipse(g, ex, 14.5, 3.0, 1.9, whites)                                   # eye white
        rect(g, ex - 1, 13.5, ex, 15.5, iris)                                    # iris/pupil 2×3
        tline(g, (ex - 3.2, 12.8), (ex + 3.2, 12.8), lid, 1.0)                 # upper lid
    for sx in (-1, 1): put(g, 13, int(cx + sx * 5.5) - 1, 'w')                   # catch-light
def brows(g, cx=40.0, ch='h', angry=False):
    for sx in (-1, 1):
        y_in, y_out = (10.5, 11.5) if not angry else (12.5, 9.5)
        tline(g, (cx + sx * 2.5, y_in), (cx + sx * 8.5, y_out), ch, 1.6)
def nose(g, cx=40.0):
    tline(g, (cx + 1, 16), (cx + 2, 20), 'K', 1.2, only='kK')                   # bridge shadow
    tline(g, (cx - 2, 21), (cx + 2.5, 21), 'K', 1.2, only='kK')                 # nostrils/base
    put(g, 20, int(cx) - 2, 'K'); put(g, 20, int(cx) + 2, 'K')
def mouth_line(g, cx=40.0, y=24, w=8, ch='o', smile=0.0):
    before = copy(g)
    tline(g, (cx - w / 2, y - smile), (cx, y + smile), ch, 1.2, only='kKw')
    tline(g, (cx, y + smile), (cx + w / 2, y - smile), ch, 1.2, only='kKw')
    return diff(before, g)

heads, unmasked, angry, side, mouths, blinks = {}, {}, {}, {}, {}, {}

# ---- Rogers: cowl (blue) with white A and swept wings, open face, chin strap, blond sideburns
def rogers_head(angry_face=False):
    g = new(SW, HEAD_H); skull(g, 'k'); neck(g, 'k', 10); ears(g, 'k'); face_shading(g)
    # cowl covers skull down to the brow line, around the ears, with a strap along the jaw
    polygon(g, [(27.5, 4), (52.5, 4), (53.5, 12), (49, 12), (46.5, 9.5), (33.5, 9.5), (31, 12), (26.5, 12)], 'p')
    ellipse(g, 40, 9, 13, 8, 'p', only='kK')
    ellipse(g, 40, 15, 12.5, 13.5, 'p', only='.')                                # fill any gaps at the skull edge
    rect(g, 26, 12, 28, 24, 'p', only='kK'); rect(g, 52, 12, 54, 24, 'p', only='kK')   # cowl sides over the ears
    tline(g, (28, 24), (33, 29), 'p', 1.4, only='kK'); tline(g, (52, 24), (47, 29), 'p', 1.4, only='kK')   # chin strap
    recolor(g, 'p', 'P', lambda c, r: c >= 49 or r <= 4)                           # cowl shading
    ellipse(g, 34, 6, 5, 2.5, 'Q', only='pP')                                      # highlight
    tline(g, (37, 9), (40, 3), 'a', 1.5, only='pPQ'); tline(g, (40, 3), (43, 9), 'a', 1.5, only='pPQ'); tline(g, (38.2, 7), (41.8, 7), 'a', 1.2, only='pPQ')   # A
    for sx in (-1, 1):                                                              # wings
        polygon(g, [(40 + sx * 12.5, 8), (40 + sx * 18, 5.5), (40 + sx * 19.5, 8.5), (40 + sx * 17, 10.5), (40 + sx * 13, 11)], 'a', only='pPQ.')
        tline(g, (40 + sx * 13.5, 9.5), (40 + sx * 17.5, 7.5), 'P', 0.9, only='a')
    eyes(g); brows(g, ch='h', angry=angry_face); nose(g)
    if angry_face:
        m = mouth_line(g, y=24.5, w=9, ch='o', smile=-0.8)
        for x in (37, 39, 41, 43): put(g, 24, x, 'w')                              # gritted teeth
        tline(g, (36, 22.5), (44, 22.5), 'K', 1.0, only='k')
    else:
        m = mouth_line(g, y=24, w=8, ch='o', smile=0.0)
    outline(g)
    return g, m
g, m = rogers_head(); heads['rogers'] = rows(g); mouths['rogers'] = m
g, _ = rogers_head(True); angry['rogers'] = rows(g)
blinks['rogers'] = '"k"'

# ---- Stark: red helmet; gold faceplate covers the whole face (straight brow edge), angular glowing slits, mouth slit, ear caps
def stark_head():
    g = new(SW, HEAD_H); skull(g, 'p'); neck(g, 'p', 10)
    face = [(28.5, 8.5), (51.5, 8.5), (52.5, 14), (52, 22), (48.5, 28.5), (40, 30.5), (31.5, 28.5), (28, 22), (27.5, 14)]
    polygon(g, face, 's')
    for sx in (-1, 1):                                                                       # red jaw pieces at the sides
        polygon(g, [(40 + sx * 12.6, 16), (40 + sx * 10.2, 17), (40 + sx * 9.6, 27), (40 + sx * 11.8, 25)], 'p', only='s')
    for sx in (-1, 1):                                                                       # eye slits: wide, canted, glowing
        pts = [(40 + sx * 3, 13.6), (40 + sx * 10.4, 12.8), (40 + sx * 10.6, 15.6), (40 + sx * 3, 16.4)]
        polygon(g, pts, 'o'); 
        inner = [(40 + sx * 3.6, 14.1), (40 + sx * 9.8, 13.4), (40 + sx * 10, 15.1), (40 + sx * 3.6, 15.9)]
        polygon(g, inner, 'c'); tline(g, (40 + sx * 4.2, 14.7), (40 + sx * 9.4, 14.2), 'w', 1.0, only='c')
    tline(g, (37.5, 18), (36.5, 22), 'R', 1.0, only='s'); tline(g, (42.5, 18), (43.5, 22), 'R', 1.0, only='s')   # nose ridge
    rect(g, 35, 24, 45, 24, 'o'); rect(g, 35, 25, 45, 25, 'R', only='s')                    # mouth slit + shadow
    tline(g, (34, 27.5), (46, 27.5), 'R', 1.0, only='s')                                    # chin plate seam
    for sx in (-1, 1): tline(g, (40 + sx * 10.5, 17), (40 + sx * 9, 27), 'R', 1.0, only='s')   # cheek seams
    tline(g, (40, 2), (40, 8), 'P', 1.0, only='p')                                           # helmet centre ridge
    recolor(g, 'p', 'P', lambda c, r: c >= 50 and r > 5)
    ellipse(g, 33, 5, 4.5, 1.8, 'Q', only='pP')
    for sx in (-1, 1): ellipse(g, 40 + sx * 12.0, 18.5, 1.8, 2.0, 'y'); ellipse(g, 40 + sx * 12.0, 18.5, 0.8, 0.9, 'd', only='y')   # ear caps
    inner_edge(g, 's', 'R'); rect(g, 29, 8, 51, 8, 'R', only='sR')                            # gold edge line, straight brow
    tline(g, (31, 10), (49, 10), 'g', 0.9, only='s')                                          # sheen just under the brow edge
    outline(g)
    return g, [(24, x) for x in range(35, 46)]
g, m = stark_head(); heads['stark'] = rows(g); mouths['stark'] = m
blinks['stark'] = 'nil'
# Stark unmasked: dark swept hair, goatee, tinted shades
def stark_unmasked():
    g = new(SW, HEAD_H); skull(g, 'k'); neck(g, 'k', 10); ears(g, 'k'); face_shading(g)
    polygon(g, [(27.5, 12), (28, 6), (33, 2.5), (40, 1.5), (47, 2.5), (52, 6), (52.5, 12), (49, 9.5), (43, 8.5), (35, 9), (31, 11.5)], 'h')   # hair
    tline(g, (31, 10), (37, 8.5), 'd', 1.0, only='h')                                          # hair sheen
    for sx in (-1, 1):                                                                         # shades
        polygon(g, [(40 + sx * 2, 12.5), (40 + sx * 10, 12), (40 + sx * 10, 16.5), (40 + sx * 3, 17)], 'd')
        tline(g, (40 + sx * 4, 13.5), (40 + sx * 8.5, 13.2), 'n', 0.9, only='d')
    rect(g, 39, 12, 40, 13, 'o')                                                               # bridge
    nose(g)
    m = mouth_line(g, y=24, w=7, ch='o', smile=0.3)
    polygon(g, [(35.5, 22), (44.5, 22), (46, 26), (43, 30), (37, 30), (34, 26)], 'h', only='kK')  # goatee
    for r_, c_ in m: put(g, r_, c_, 'o')
    tline(g, (36, 26.5), (44, 26.5), 'k', 1.0, only='h')                                       # lip gap in the goatee
    outline(g)
    return g, m
g, m = stark_unmasked(); unmasked['stark'] = rows(g); mouths['stark_unmasked'] = m

# ---- Parker: full mask, big teardrop lenses with black rims, web radiating from the nose bridge
def parker_head():
    g = new(SW, HEAD_H); skull(g, 'p'); neck(g, 'p', 8)
    recolor(g, 'p', 'P', lambda c, r: c >= 50 or r <= 3)
    ellipse(g, 34, 5.5, 5, 2.4, 'Q', only='pP')
    for sx in (-1, 1):                                                                         # lenses
        pts = [(40 + sx * 2.5, 17.5), (40 + sx * 4, 12), (40 + sx * 9, 9.5), (40 + sx * 12, 12.5), (40 + sx * 11, 18), (40 + sx * 6, 20)]
        polygon(g, pts, 'o');
        inner = [(40 + sx * 3.5, 17), (40 + sx * 4.8, 13), (40 + sx * 9, 11), (40 + sx * 10.8, 13.3), (40 + sx * 10, 17), (40 + sx * 6.2, 18.7)]
        polygon(g, inner, 'w')
        tline(g, (40 + sx * 5.5, 13), (40 + sx * 8.5, 12), 'n', 0.9, only='w')                 # lens sheen
    # web: radial lines from the bridge, concentric arcs
    for a in range(0, 360, 30):
        rad = math.radians(a + 15); tline(g, (40, 13), (40 + 30 * math.cos(rad), 13 + 30 * math.sin(rad)), 'o', 0.9, only='pPQ')
    for rr in (5, 10, 15, 20): ring(g, 40, 13, rr * 1.05, rr, 'o', 0.9, only='pPQ')
    tline(g, (37, 25), (43, 25), 'P', 1.0, only='p')                                            # mouth crease under the mask
    outline(g)
    return g, [(25, x) for x in range(37, 44)]
g, m = parker_head(); heads['parker'] = rows(g); mouths['parker'] = m
blinks['parker'] = 'nil'
def parker_unmasked():
    g = new(SW, HEAD_H); skull(g, 'k'); neck(g, 'k', 8); ears(g, 'k'); face_shading(g)
    polygon(g, [(27.5, 12), (28, 5), (34, 2.5), (46, 2.5), (52, 5), (52.5, 12), (52, 8.5), (28, 8.5)], 'p')   # rolled-up mask
    tline(g, (29, 8.3), (51, 8.3), 'P', 1.2, only='p'); tline(g, (30, 5.5), (50, 5.5), 'o', 0.8, only='p')    # roll folds
    polygon(g, [(29, 9), (51, 9), (49, 12), (44, 10.5), (36, 10.5), (31, 12)], 'a' if False else 'h', only='kK')   # hair peeking out
    eyes(g); brows(g, ch='h'); nose(g)
    m = mouth_line(g, y=24, w=8, ch='o', smile=0.6)
    outline(g)
    return g, m
g, m = parker_unmasked(); unmasked['parker'] = rows(g); mouths['parker_unmasked'] = m

# ---- Logan: yellow cowl; one dark navy shape wraps the eyes and sweeps up into the two points; white canted eyes; open jaw
def logan_head():
    g = new(SW, HEAD_H); skull(g, 'k'); neck(g, 'k', 12); ears(g, 'k'); face_shading(g)
    # yellow cowl: whole skull down to the cheekbones, sides down along the jaw
    polygon(g, [(27.5, 22), (27.5, 8), (33, 2.5), (47, 2.5), (52.5, 8), (52.5, 22), (49.5, 20), (47, 18.5), (33, 18.5), (30.5, 20)], 'p')
    ellipse(g, 40, 15, 12.5, 13.5, 'p', only='.')
    for sx in (-1, 1): polygon(g, [(40 + sx * 12.6, 20), (40 + sx * 12.6, 27), (40 + sx * 10.5, 28), (40 + sx * 9.5, 20)], 'p', only='kK')   # cowl edge along the jaw
    # dark mask: domino around the eyes sweeping outward/up into the points
    dark = [(33.5, 10.5), (46.5, 10.5), (48.5, 11.5), (50, 7), (57.5, -1.5), (54, 6), (52.5, 11), (51, 15.5), (47.5, 18), (40, 17), (32.5, 18), (29, 15.5), (27.5, 11), (26, 6), (22.5, -1.5), (30, 7), (31.5, 11.5)]
    polygon(g, dark, 's')
    for sx in (-1, 1):                                                                            # white eyes, canted (outer corners lower)
        polygon(g, [(40 + sx * 3.2, 12.6), (40 + sx * 9.8, 13.6), (40 + sx * 9.6, 15.8), (40 + sx * 3.4, 15.4)], 'w')
    recolor(g, 'p', 'P', lambda c, r: c >= 49.5 and r > 4)
    ellipse(g, 34, 5.5, 4.5, 1.8, 'Q', only='pP')
    for sx in (-1, 1): tline(g, (40 + sx * 12.4, 8), (40 + sx * 12.4, 22), 'P', 0.9, only='p')  # cowl side seam
    for sx in (-1, 1): polygon(g, [(40 + sx * 12.6, 19), (40 + sx * 12.6, 27.5), (40 + sx * 9, 29), (40 + sx * 8.5, 24), (40 + sx * 10.5, 19)], 'h', only='kKp')   # sideburns
    tline(g, (41, 18), (42, 21.5), 'K', 1.0, only='k'); tline(g, (38.5, 22), (42.5, 22), 'K', 1.0, only='k')   # nose
    m = mouth_line(g, y=24.5, w=9, ch='o', smile=-0.6)
    tline(g, (37, 27), (43, 27), 'K', 1.0, only='k')                                              # chin crease
    outline(g)
    return g, m
g, m = logan_head(); heads['logan'] = rows(g); mouths['logan'] = m
blinks['logan'] = '"s"'
def logan_unmasked():
    g = new(SW, HEAD_H); skull(g, 'k'); neck(g, 'k', 12); ears(g, 'k'); face_shading(g)
    polygon(g, [(27.5, 13), (28, 6), (33, 3), (40, 2), (47, 3), (52, 6), (52.5, 13), (49, 9.5), (44, 8.5), (36, 8.5), (31, 10.5)], 'h')   # hair
    for sx in (-1, 1): polygon(g, [(40 + sx * 8, 7), (40 + sx * 16, -1.5), (40 + sx * 12.5, 9.5)], 'h')     # hair points
    for sx in (-1, 1): polygon(g, [(40 + sx * 12.6, 15), (40 + sx * 12.6, 27.5), (40 + sx * 9, 29), (40 + sx * 8.5, 22)], 'h', only='kK')  # sideburns
    eyes(g); brows(g, ch='h', angry=True)
    tline(g, (41, 17), (42, 21.5), 'K', 1.0, only='k'); tline(g, (38.5, 22), (42.5, 22), 'K', 1.0, only='k')
    m = mouth_line(g, y=24.5, w=9, ch='o', smile=-0.8)
    for x in (37, 39, 41, 43): put(g, 24, x, 'w')
    outline(g)
    return g, m
g, m = logan_unmasked(); unmasked['logan'] = rows(g); mouths['logan_unmasked'] = m

# ---- profile heads (facing +x)
def skull_side(g, ch):
    ellipse(g, 38, 15, 13.5, 13.5, ch)
    polygon(g, [(27, 15), (51, 15), (53, 21), (49, 28), (39, 30.5), (30, 27)], ch)
    polygon(g, [(49, 16.5), (55.5, 21), (49, 24)], ch)                                          # nose
def neck_side(g, ch): rect(g, 31, 27, 42, 35, ch)
def ear_side(g): ellipse(g, 32.5, 17.5, 2.4, 3.4, 'k'); ellipse(g, 32.5, 17.5, 1.2, 1.8, 'K', only='k')
def eye_side(g):
    ellipse(g, 47, 14.5, 2.8, 1.8, 'w'); rect(g, 47, 13.5, 48, 15.5, 'e'); tline(g, (44.5, 12.8), (49.5, 12.5), 'o', 1.0)
def mouth_side(g, y=24, ch='o'):
    tline(g, (44, y), (50.5, y - 0.3), ch, 1.2, only='kK')
def rogers_side():
    g = new(SW, HEAD_H); skull_side(g, 'k'); neck_side(g, 'k'); ear_side(g)
    recolor(g, 'k', 'K', lambda c, r: r >= 27 or (c <= 30 and r > 12))
    polygon(g, [(24.5, 4), (51, 4), (52, 12), (43, 10), (31, 12), (25, 15)], 'p'); ellipse(g, 38, 15, 13.5, 13.5, 'p', only='.')
    polygon(g, [(24.5, 12), (30.5, 12), (34, 21), (37, 29), (33, 29), (26, 24)], 'p', only='kK')        # cowl side + strap
    recolor(g, 'p', 'P', lambda c, r: c <= 27 or r <= 4)
    polygon(g, [(29, 9.5), (37, 5.5), (40, 8.5), (36, 12), (31, 13.5)], 'a', only='pP')                   # wing
    tline(g, (31, 12), (37, 7.5), 'P', 0.9, only='a')
    tline(g, (46, 9), (48, 4.5), 'a', 1.4, only='pP'); tline(g, (48, 4.5), (50, 9), 'a', 1.4, only='pP')  # A at the front
    eye_side(g); tline(g, (44, 10.8), (50.5, 11.2), 'h', 1.5)
    mouth_side(g); outline(g); return rows(g)
side['rogers'] = rogers_side()
def stark_side():
    g = new(SW, HEAD_H); skull_side(g, 'p'); neck_side(g, 'p')
    polygon(g, [(36, 8.5), (52, 8.5), (56.5, 20), (52, 28.5), (42, 30.5), (35, 27)], 's')
    tline(g, (37, 8.5), (51, 8.5), 'R', 1.0, only='s'); inner_edge(g, 's', 'R')
    polygon(g, [(44, 13.2), (55, 12.6), (55.2, 15.4), (44, 15.9)], 'o'); polygon(g, [(44.6, 13.7), (54.4, 13.2), (54.5, 14.9), (44.6, 15.4)], 'c')
    tline(g, (45.5, 14.4), (53.5, 14), 'w', 0.9, only='c')
    rect(g, 45, 24, 52, 24, 'o'); tline(g, (43, 27.5), (52, 27.5), 'R', 1.0, only='s')
    ellipse(g, 33, 18.5, 2.0, 2.2, 'y'); ellipse(g, 33, 18.5, 0.9, 1.0, 'd', only='y')
    tline(g, (30, 3), (36, 2.5), 'Q', 1.0, only='p')
    recolor(g, 'p', 'P', lambda c, r: c <= 27 or r <= 2)
    outline(g); return rows(g)
side['stark'] = stark_side()
def parker_side():
    g = new(SW, HEAD_H); skull_side(g, 'p'); neck_side(g, 'p')
    recolor(g, 'p', 'P', lambda c, r: c <= 27 or r <= 3)
    polygon(g, [(35, 11), (44, 8.5), (53, 12.5), (54, 18), (46, 20.5), (36, 17)], 'o')
    polygon(g, [(37, 12), (44, 10.2), (51.5, 13.3), (52, 17), (46, 19), (38, 16.2)], 'w')
    tline(g, (40, 12.5), (47, 11.5), 'n', 0.9, only='w')
    for a in range(0, 360, 30):
        rad = math.radians(a + 15); tline(g, (46, 14), (46 + 30 * math.cos(rad), 14 + 30 * math.sin(rad)), 'o', 0.9, only='pP')
    for rr in (6, 11, 16, 21): ring(g, 46, 14, rr * 1.05, rr, 'o', 0.9, only='pP')
    outline(g); return rows(g)
side['parker'] = parker_side()
def logan_side():
    g = new(SW, HEAD_H); skull_side(g, 'k'); neck_side(g, 'k'); ear_side(g)
    recolor(g, 'k', 'K', lambda c, r: r >= 27 or (c <= 30 and r > 12))
    polygon(g, [(24.5, 22), (24.5, 8), (31, 3), (40, 2), (47, 2.5), (51.5, 6), (52.5, 12), (47, 18), (36, 18), (27, 20)], 'p')
    ellipse(g, 38, 15, 13.5, 13.5, 'p', only='.')
    polygon(g, [(32, 10), (44, 9.5), (53.5, 11), (55, 16), (46, 18), (36, 18), (31, 15), (33, 5), (38, -1.5), (41, 6)], 's')   # dark mask + front point
    polygon(g, [(25, 9), (27, -1.5), (33, 6), (31, 12)], 's')                                                                   # back point
    polygon(g, [(43, 12.6), (53, 13.4), (52.8, 15.8), (43.2, 15.4)], 'w')
    polygon(g, [(26, 15), (33, 17), (34, 28), (27, 26)], 'h', only='kKp')                                                       # sideburn
    recolor(g, 'p', 'P', lambda c, r: c <= 27 or r <= 3)
    mouth_side(g, y=24.5); tline(g, (45, 22.3), (50, 22), 'K', 1.0, only='k')
    outline(g); return rows(g)
side['logan'] = logan_side()
for k, v in list(heads.items()) + list(unmasked.items()) + list(angry.items()) + list(side.items()):
    assert len(v) == HEAD_H and all(len(r) == SW for r in v), k

# ---------------------------------------------------------------- bodies (per physique, sprite coords; body grid = rows 36…95)
def torso_pts(P, y0=None, squash=1.0):
    sh, ch, wa, hp, T = P['shoulder'], P['chest'], P['waist'], P['hip'], P['T'] * squash
    top = shoulder_y(P) if y0 is None else y0
    return [(CX - sh / 2 + 3, top), (CX + sh / 2 - 3, top), (CX + sh / 2, top + 4), (CX + ch / 2, top + 12 * squash),
            (CX + wa / 2, top + T - 7), (CX + hp / 2, top + T), (CX - hp / 2, top + T), (CX - wa / 2, top + T - 7),
            (CX - ch / 2, top + 12 * squash), (CX - sh / 2, top + 4)]

def muscles(g, P, top, only='T'):
    sh, T = P['shoulder'], P['T']
    for sx in (-1, 1): ellipse(g, CX + sx * (sh / 2 - 4.5), top + 4.5, 5.0, 3.2, 'Q', only=only)        # deltoids
    for sx in (-1, 1): ellipse(g, CX + sx * 8.5, top + 10, 7.5, 4.6, 'Q', only=only)                      # pecs
    tline(g, (CX, top + 5), (CX, top + 15), 'P', 1.0, only=only + 'Q')                                       # sternum
    for sx in (-1, 1): tline(g, (CX + sx * 2, top + 15), (CX + sx * 15, top + 13.5), 'P', 1.0, only=only + 'Q')
    tline(g, (CX, top + 17), (CX, top + T - 7), 'P', 1.0, only=only)                                        # linea alba
    for yy in (top + 19, top + 23): tline(g, (CX - 6, yy), (CX + 6, yy), 'P', 1.0, only=only)              # abs
    for sx in (-1, 1): tline(g, (CX + sx * (P['chest'] / 2 - 1), top + 13), (CX + sx * (P['waist'] / 2 + 1), top + T - 6), 'P', 1.2, only=only)   # obliques / lats

def belt(g, P, top, ch='G', buckle='y'):
    T, hp, wa = P['T'], P['hip'], P['waist']
    polygon(g, [(CX - wa / 2 - 1, top + T - 5), (CX + wa / 2 + 1, top + T - 5), (CX + hp / 2, top + T - 1), (CX - hp / 2, top + T - 1)], ch, only='TQPasw')
    rect(g, CX - 2.5, top + T - 4, CX + 1.5, top + T - 2, buckle)

def legs(g, P, hipY, ground=95, spread=0.0):
    hp, thigh, calf, boot = P['hip'], P['thigh'], P['calf'], P['boot']
    kneeY = hipY + (ground - hipY) * 0.52
    bootTop = ground - 11
    for sx in (-1, 1):
        hx = CX + sx * (hp / 4 + 0.5)
        kx = CX + sx * (hp / 4 + 1.5 + spread)
        ax = CX + sx * (hp / 4 + 1.5 + spread * 1.4)
        limb(g, (hx, hipY - 3), (kx, kneeY), thigh, calf + 1, 'L')
        limb(g, (kx, kneeY), (ax, bootTop + 3), calf + 1, calf - 1, 'L')
        rrect(g, ax - boot / 2, bootTop, ax + boot / 2 - 1, ground, 3, 'B')
        rect(g, ax - boot / 2 + 1, bootTop + 1, ax + boot / 2 - 2, bootTop + 1, 'S', only='B')             # cuff
        rect(g, ax - boot / 2, ground - 1, ax + boot / 2 - 1, ground, 'S', only='B')                       # sole
        if P.get('armour'):
            rrect(g, kx - calf / 2 + 1, kneeY - 3, kx + calf / 2 - 2, kneeY + 2, 2, 's', only='L')            # gold knee plate
            polygon(g, [(kx - calf / 2 + 1.5, kneeY + 3), (kx + calf / 2 - 1.5, kneeY + 3), (ax + calf / 2 - 2.5, bootTop - 1), (ax - calf / 2 + 2.5, bootTop - 1)], 's', only='L')   # shin plate
            tline(g, (hx + sx * 2, hipY), (kx + sx * 1.5, kneeY - 4), 'P', 1.2, only='L')                     # thigh plate seam
            tline(g, (hx - sx * (thigh / 2 - 2.5), hipY + 1), (kx - sx * (calf / 2 - 2), kneeY - 4), 'Q', 0.9, only='L')   # sheen
        else:
            tline(g, (kx - 3, kneeY + 1), (kx + 3, kneeY + 1), 'N', 1.0, only='L')                             # knee
            tline(g, (hx + sx * 1.5, hipY), (kx + sx * 1.0, kneeY - 2), 'N', 1.2, only='L')                     # thigh shading (inner)
        tline(g, (hx - sx * (thigh / 2 - 1.5), hipY), (kx - sx * (calf / 2 - 1), kneeY - 3), 'Q' if False else 'L', 1.0, only='L')
    tline(g, (CX, hipY - 2), (CX, hipY + 6), 'N', 1.4, only='L')                                            # gap between the legs

def suit(g, hero, P, top):
    """Per-hero suit decoration on the standing torso (torso letter T)."""
    T, sh, ch, wa, hp = P['T'], P['shoulder'], P['chest'], P['waist'], P['hip']
    if hero == 'rogers':
        # white star on the chest, red/white stripes on the abdomen, brown belt with straps
        cx, cy, R = CX, top + 9.5, 6.5
        pts = []
        for i in range(10):
            a = -math.pi / 2 + i * math.pi / 5; rr = R if i % 2 == 0 else R * 0.42
            pts.append((cx + rr * math.cos(a), cy + rr * math.sin(a)))
        polygon(g, pts, 'a', only='TQP')
        for i, x0 in enumerate(range(int(CX - wa / 2 - 1), int(CX + wa / 2 + 1), 4)):
            rect(g, x0, top + 17, x0 + 3, top + T - 6, 'a' if i % 2 == 0 else 's', only='TQP')
        for x0 in range(int(CX - wa / 2 - 1), int(CX + wa / 2 + 1), 4): tline(g, (x0 + .5, top + 17), (x0 + .5, top + T - 6), 'o', 0.6, only='as')
        tline(g, (CX - sh / 2 + 4, top + 1), (CX - 6, top + T - 6), 'd', 1.6, only='TQPas')                # harness straps
        tline(g, (CX + sh / 2 - 4, top + 1), (CX + 6, top + T - 6), 'd', 1.6, only='TQPas')
        belt(g, P, top, ch='d', buckle='y')
    elif hero == 'stark':
        # Mark-style armour: red chest plate with a gold collar V, arc reactor housing, segmented gold abdomen,
        # red hip plates, gold shin plates, panel seams and sheen lines
        for sx in (-1, 1): polygon(g, [(CX + sx * (sh / 2 - 1), top + 1), (CX + sx * (sh / 2 + 1), top + 8), (CX + sx * (ch / 2 - 2), top + 12), (CX + sx * (ch / 2 - 6), top + 2)], 's', only='TQP')   # shoulder plates
        polygon(g, [(CX - 9, top + 1), (CX + 9, top + 1), (CX + 4, top + 7), (CX - 4, top + 7)], 's', only='TQP')                  # collar V
        polygon(g, [(CX - ch / 2 + 3, top + 12), (CX - 10, top + 3), (CX - 5, top + 8), (CX - 7, top + 17)], 'P', only='T')          # pectoral plate shadows
        polygon(g, [(CX + ch / 2 - 3, top + 12), (CX + 10, top + 3), (CX + 5, top + 8), (CX + 7, top + 17)], 'P', only='T')
        tline(g, (CX - ch / 2 + 4, top + 4), (CX - 12, top + 3), 'Q', 1.0, only='T'); tline(g, (CX + 12, top + 3), (CX + ch / 2 - 4, top + 4), 'Q', 1.0, only='T')   # sheen
        ellipse(g, CX, top + 10, 4.6, 4.6, 'y'); ellipse(g, CX, top + 10, 3.2, 3.2, 'a'); ellipse(g, CX, top + 10, 1.4, 1.4, 'w')    # arc reactor
        for k in range(3):                                                                                                        # gold abdominal segments
            y0 = top + 17 + k * 3
            polygon(g, [(CX - wa / 2 + 1 + k, y0), (CX + wa / 2 - 1 - k, y0), (CX + wa / 2 - 2 - k, y0 + 2.5), (CX - wa / 2 + 2 + k, y0 + 2.5)], 's', only='TQP')
            tline(g, (CX - wa / 2 + 2 + k, y0 + 2.7), (CX + wa / 2 - 2 - k, y0 + 2.7), 'R', 0.9, only='sTQP')
        tline(g, (CX, top + 17), (CX, top + T - 2), 'R', 1.0, only='s')
        for sx in (-1, 1): tline(g, (CX + sx * (ch / 2 - 1), top + 13), (CX + sx * (wa / 2 + 2), top + T - 5), 'P', 1.2, only='T')  # side plate seams
        polygon(g, [(CX - hp / 2 - 1, top + T - 4), (CX + hp / 2 + 1, top + T - 4), (CX + hp / 2, top + T), (CX - hp / 2, top + T)], 'P', only='TQPs')   # hip plate
        rect(g, CX - 2.5, top + T - 3, CX + 1.5, top + T - 1, 'y')
    elif hero == 'parker':
        # web on the red torso, blue sides and lower abdomen, black spider emblem
        rect(g, CX - wa / 2 - 6, top + 16, CX + wa / 2 + 6, top + T, 's', only='TQP')                          # blue lower torso
        for sx in (-1, 1): polygon(g, [(CX + sx * (ch / 2 + 1), top + 5), (CX + sx * (ch / 2 + 1), top + 16), (CX + sx * (ch / 2 - 5), top + 16), (CX + sx * (ch / 2 - 3), top + 6)], 's', only='TQP')   # blue sides
        for a in range(0, 360, 30):
            rad = math.radians(a + 15); tline(g, (CX, top + 7), (CX + 26 * math.cos(rad), top + 7 + 26 * math.sin(rad)), 'o', 0.7, only='TQP')
        for rr in (5, 10, 15): ring(g, CX, top + 7, rr * 1.15, rr, 'o', 0.7, only='TQP')
        ellipse(g, CX, top + 9, 1.8, 3.5, 'o'); ellipse(g, CX, top + 5.5, 1.2, 1.4, 'o')                        # spider body + head
        for sx in (-1, 1):
            for (dx, dy, ex, ey) in ((2, 8, 8, 5), (2, 9, 9, 9), (2, 10, 8, 13), (1.5, 11, 6, 15)):
                tline(g, (CX + sx * dx, top + dy), (CX + sx * ex, top + ey), 'o', 0.9, only='TQPs')
        belt(g, P, top, ch='s', buckle='s')
    elif hero == 'logan':
        # yellow torso, blue shoulders and side panels, red belt with an X buckle
        for sx in (-1, 1): polygon(g, [(CX + sx * (sh / 2 - 1), top), (CX + sx * (sh / 2 + 1), top + 6), (CX + sx * (ch / 2), top + 13), (CX + sx * (ch / 2 - 2), top + T - 6), (CX + sx * (wa / 2 + 5), top + T - 6), (CX + sx * (ch / 2 - 7), top + 12), (CX + sx * (sh / 2 - 8), top)], 's', only='TQP')
        belt(g, P, top, ch='a', buckle='a')
        rect(g, CX - 3.5, top + T - 5, CX + 2.5, top + T - 1, 'a'); tline(g, (CX - 2.5, top + T - 4.5), (CX + 1.5, top + T - 1.5), 'o', 0.9); tline(g, (CX + 1.5, top + T - 4.5), (CX - 2.5, top + T - 1.5), 'o', 0.9)

def stand_core(hero, P):
    g = new()
    top = shoulder_y(P)
    legs(g, P, hip_y(P))
    polygon(g, torso_pts(P), 'T')
    if not P.get('armour'): muscles(g, P, top)
    suit(g, hero, P, top)
    outline(g)
    return g

# ---- arms (sprite coords). Role letters A (arm) / H (hand); mapped per hero in Swift.
def hand(g, cx, cy, size, angle=0.0, open_hand=False, fingers=True):
    """Fist (or open hand) centred at (cx, cy); `angle` (degrees) tilts the finger lines."""
    s = size
    rrect(g, cx - s / 2, cy - s / 2, cx + s / 2 - 1, cy + s / 2 - 1, 3, 'H')
    if fingers:
        ca, sa = math.cos(math.radians(angle)), math.sin(math.radians(angle))
        offs = (-s / 4, 0, s / 4) if open_hand else (-s / 6, s / 6)
        for o in offs:
            x0, y0 = cx + o * ca - (s / 2 - 1) * sa, cy + o * sa + (s / 2 - 1) * ca
            x1, y1 = cx + o * ca + (s / 2 - 2) * sa, cy + o * sa - (s / 2 - 2) * ca
            tline(g, (x0, y0), (x1, y1), 'o', 0.9, only='H')
    return (cy, cx)

def arm(g, P, pts, cuff=True, hand_angle=0.0, open_hand=False, hand_size=None):
    """pts = [shoulder, elbow, wrist]. Draws upper arm, forearm, fist. Returns hand centre (row, col)."""
    (sx, sy), (ex, ey), (wx, wy) = pts
    up, fo = P['upper'], P['fore']
    armour = P.get('armour', False)
    limb(g, (sx, sy), (ex, ey), up, up - 2, 's' if armour else 'A')                                          # armour: gold bicep plate
    limb(g, (ex, ey), (wx, wy), fo + 1, fo - 1, 'A')
    if armour:
        tline(g, (ex - 3, ey), (ex + 3, ey), 'o', 1.0, only='As')                                           # elbow joint seam
        tline(g, (sx + (ex - sx) * 0.15, sy + (ey - sy) * 0.15), (sx + (ex - sx) * 0.85, sy + (ey - sy) * 0.85), 'g', 0.9, only='s')   # plate sheen
        tline(g, (ex + (wx - ex) * 0.3, ey + (wy - ey) * 0.3), (ex + (wx - ex) * 0.9, ey + (wy - ey) * 0.9), 'P', 1.0, only='A')      # gauntlet seam
    else:
        tline(g, (ex - 1, ey), (ex + 1, ey), 'P', 1.0, only='A')                                           # elbow crease
    hs = hand_size or P['fist']
    L = math.hypot(wx - ex, wy - ey) or 1
    hx, hy = wx + (wx - ex) / L * (hs / 2 - 1), wy + (wy - ey) / L * (hs / 2 - 1)
    hc = hand(g, hx, hy, hs, angle=hand_angle, open_hand=open_hand)
    if cuff: tline(g, (wx - (wy - ey) / L * hs / 2, wy + (wx - ex) / L * hs / 2), (wx + (wy - ey) / L * hs / 2, wy - (wx - ex) / L * hs / 2), 'R', 1.4, only='HA')
    return hc

def arm_part(P, pts, **kw):
    g = new(); hc = arm(g, P, pts, **kw); outline(g); return px(g), hc

def arms_for(P):
    top = shoulder_y(P); sh = P['shoulder'] / 2
    S = (CX + sh - 2.5, top + 4)                                                                             # right shoulder pivot
    parts, anchors = {}, {}
    # hanging at the side (idle)
    parts['downRight'], anchors['handDown'] = arm_part(P, [S, (CX + sh + 3, top + 15), (CX + sh + 3.5, top + 25)], hand_angle=0)
    # raised straight up beside the head
    parts['raisedRight'], anchors['fistUp'] = arm_part(P, [S, (CX + sh + 7, top - 5), (CX + sh + 5, top - 19)], hand_angle=90)
    # straight out to the side
    parts['outRight'], anchors['handOut'] = arm_part(P, [S, (CX + sh + 12, top + 3.5), (min(72, CX + sh + 24), top + 3)], hand_angle=90)
    # hand at the mouth (drink / eat)
    parts['drinkRight'], anchors['handMouth'] = arm_part(P, [S, (CX + sh + 7, top + 14), (CX + 9, top - 9)], hand_angle=20, hand_size=P['fist'] - 1)
    # forearm across the chest, checking the wrist
    parts['watchRight'], anchors['handWatch'] = arm_part(P, [S, (CX + sh + 5, top + 15), (CX + 3, top + 12)], hand_angle=-70)
    # arm forward, open palm to the viewer
    parts['palmsRight'], anchors['palm'] = arm_part(P, [S, (CX + sh + 9, top + 13), (CX + sh + 11, top + 3)], hand_angle=90, open_hand=True, hand_size=P['fist'] + 2)
    return parts, anchors

# ---- claws (Logan): three blades from a fist, direction (dx, dy) unit-ish
def claws_from(hc, dx, dy, length=13, spread=3.5):
    g = new(); r0, c0 = hc
    nx, ny = -dy, dx                                                                                          # perpendicular
    for k in (-1, 0, 1):
        x0, y0 = c0 + nx * k * spread + dx * 3, r0 + ny * k * spread + dy * 3
        tline(g, (x0, y0), (x0 + dx * length, y0 + dy * length), 'y', 1.6)
        tline(g, (x0 + dx * 2, y0 + dy * 2), (x0 + dx * (length - 2), y0 + dy * (length - 2)), 'w', 0.7, only='y')
    return px(g)

# ---- props at the hands
def bottle(hc, tilt):
    g = new(); r0, c0 = hc
    a = math.radians(tilt)
    def pt(dx, dy): return (c0 + dx * math.cos(a) - dy * math.sin(a), r0 + dx * math.sin(a) + dy * math.cos(a))
    tline(g, pt(0, 3), pt(0, -9), 'c', 5.5); tline(g, pt(0, -9), pt(0, -13), 'c', 3.2); tline(g, pt(0, -13), pt(0, -15), 'b', 3.4)   # body, neck, cap
    tline(g, pt(-1, 0), pt(-1, -7), 'w', 1.2, only='c')                                                      # highlight
    tline(g, pt(0, 1), pt(0, -1), 'a', 5.0, only='c')                                                        # label band
    outline(g)
    return px(g)
def burger(hc):
    g = new(); r0, c0 = hc; cx, cy = c0 + 2, r0 - 4
    ellipse(g, cx, cy - 3, 7.5, 3.2, 'f'); rect(g, cx - 7, cy - 2, cx + 6, cy - 1, 'f')                        # top bun
    rect(g, cx - 7.5, cy, cx + 6.5, cy, 'g'); rect(g, cx - 8, cy + 1, cx + 7, cy + 2, 'd'); rect(g, cx - 7.5, cy + 3, cx + 6.5, cy + 3, 'r')   # cheese, patty, tomato
    rrect(g, cx - 7, cy + 4, cx + 6, cy + 6, 2, 'f')                                                           # bottom bun
    for x in (cx - 4, cx, cx + 3): put(g, int(cy - 4), int(x), 'w')                                             # sesame
    outline(g)
    return px(g)
def watch_face(hc):
    g = new(); r0, c0 = hc
    rrect(g, c0 - 3, r0 - 3, c0 + 2, r0 + 2, 1.5, 'y'); rect(g, c0 - 2, r0 - 2, c0 + 1, r0 + 1, 'o'); put(g, r0 - 1, c0 - 1, 'c'); put(g, r0, c0, 'c')
    return px(g)
def helmet_prop():
    g = new()
    cx, cy = 66, 84
    ellipse(g, cx, cy, 9.5, 10, 'p'); polygon(g, [(cx - 7, cy - 4), (cx + 7, cy - 4), (cx + 7, cy + 4), (cx + 4, cy + 9), (cx - 4, cy + 9), (cx - 7, cy + 4)], 's')
    for sx in (-1, 1): polygon(g, [(cx + sx * 1.5, cy - 1), (cx + sx * 6, cy - 2), (cx + sx * 6, cy), (cx + sx * 1.5, cy + .5)], 'c')
    rect(g, cx - 2, cy + 5, cx + 2, cy + 5, 'o'); recolor(g, 'p', 'P', lambda c, r: c >= cx + 7)
    outline(g)
    return px(g)
def zzz_prop():
    g = new()
    for (x, y, s) in ((58, 12, 5), (66, 4, 7)):
        tline(g, (x, y), (x + s, y), 'z', 1.4); tline(g, (x + s, y), (x, y + s), 'z', 1.4); tline(g, (x, y + s), (x + s, y + s), 'z', 1.4)
    return px(g)
def shield_rest(P):
    g = new()
    top = shoulder_y(P); sh = P['shoulder'] / 2
    cx, cy, R, sq = CX - sh - 4, top + 20, 19.0, 0.6
    star = []
    for i in range(10):
        ang = -math.pi / 2 + i * math.pi / 5; rr = (0.30 if i % 2 == 0 else 0.13) * R
        star.append((rr * math.cos(ang), rr * math.sin(ang)))
    for r in range(SH):
        for c in range(SW):
            lx = (c + .5 - cx) / sq; ly = r + .5 - cy
            d = math.hypot(lx, ly) / R
            if d > 1.0: continue
            ch = 'o' if d > 0.94 else 'r' if d > 0.76 else 'w' if d > 0.57 else 'r' if d > 0.38 else 'b'
            if d <= 0.38 and inside(star, lx, ly): ch = 'w'
            if d > 0.86 and lx < 0: ch = 'y'
            put(g, r, c, ch)
    return px(g)

# ---- full-body variants (arms baked in)
def crouch_body(hero, P):
    """Superhero landing: left knee down, right foot planted forward, right fist on the ground, left arm back."""
    g = new(); top = shoulder_y(P) + 14; hipY = top + 16; ground = 95
    sh = P['shoulder'] / 2
    # right leg (viewer's right): thigh forward-out, shin down, boot flat
    limb(g, (CX + 5, hipY - 2), (CX + 20, hipY - 3), P['thigh'], P['calf'] + 1, 'L')
    limb(g, (CX + 20, hipY - 3), (CX + 24, ground - 6), P['calf'] + 1, P['calf'] - 1, 'L')
    rrect(g, CX + 17, ground - 10, CX + 32, ground, 3, 'B'); rect(g, CX + 17, ground - 1, CX + 32, ground, 'S', only='B')
    # left leg kneeling: thigh down-left to the knee on the ground; boot toe behind
    rrect(g, CX - 25, ground - 6, CX - 14, ground, 3, 'B'); rect(g, CX - 25, ground - 1, CX - 14, ground, 'S', only='B')
    limb(g, (CX - 6, hipY - 2), (CX - 17, ground - 3), P['thigh'], P['calf'], 'L')
    ellipse(g, CX - 18, ground - 3, 4, 2.5, 'N', only='L')
    # torso leaning forward, slightly compressed
    polygon(g, torso_pts(P, y0=top, squash=0.62), 'T'); (None if P.get('armour') else muscles(g, P, top, only='T')); suit(g, hero, P, top)
    # right arm: down to a fist on the ground between the legs
    hc = arm(g, P, [(CX + sh - 2, top + 3), (CX + sh + 8, top + 12), (CX + 8, ground - 7)], hand_angle=0)
    # left arm: swept back and up
    arm(g, P, [(CX - sh + 2, top + 3), (CX - sh - 8, top - 3), (CX - sh - 12, top - 14)], hand_angle=60)
    outline(g)
    return g, hc

def wolf_body(hero, P):
    """Low animal crouch: both boots wide and flat, knees up, both fists on the ground."""
    g = new(); top = shoulder_y(P) + 18; hipY = top + 13; ground = 95
    sh = P['shoulder'] / 2
    for sx in (-1, 1):
        limb(g, (CX + sx * 6, hipY - 1), (CX + sx * 24, hipY - 6), P['thigh'], P['calf'] + 1, 'L')
        limb(g, (CX + sx * 24, hipY - 6), (CX + sx * 26, ground - 6), P['calf'] + 1, P['calf'] - 1, 'L')
        rrect(g, CX + sx * 26 - P['boot'] / 2, ground - 9, CX + sx * 26 + P['boot'] / 2 - 1, ground, 3, 'B'); rect(g, CX + sx * 26 - P['boot'] / 2, ground - 1, CX + sx * 26 + P['boot'] / 2 - 1, ground, 'S', only='B')
    polygon(g, torso_pts(P, y0=top, squash=0.5), 'T'); (None if P.get('armour') else muscles(g, P, top, only='T')); suit(g, hero, P, top)
    hcs = []
    for sx in (-1, 1):
        hcs.append(arm(g, P, [(CX + sx * (sh - 2), top + 3), (CX + sx * (sh + 6), top + 10), (CX + sx * 11, ground - 7)], hand_angle=0))
    outline(g)
    return g, hcs

def sit_body(hero, P):
    """Sitting cross-legged; left hand on the knee, right arm added by Swift (drinkRight shifted)."""
    g = new(); top = shoulder_y(P) + 20; hipY = top + P['T'] - 4; ground = 95
    sh = P['shoulder'] / 2
    limb(g, (CX + 6, hipY - 3), (CX + 24, hipY + 3), P['thigh'], P['thigh'] - 2, 'L')                       # right thigh out
    limb(g, (CX - 6, hipY - 3), (CX - 24, hipY + 3), P['thigh'], P['thigh'] - 2, 'L')                       # left thigh out
    limb(g, (CX + 24, hipY + 3), (CX - 6, ground - 4), P['calf'], P['calf'] - 2, 'L')                       # shins crossing
    limb(g, (CX - 24, hipY + 3), (CX + 6, ground - 4), P['calf'], P['calf'] - 2, 'L')
    rrect(g, CX - 13, ground - 7, CX - 1, ground, 3, 'B'); rrect(g, CX, ground - 7, CX + 12, ground, 3, 'B')
    rect(g, CX - 13, ground - 1, CX + 12, ground, 'S', only='B')
    polygon(g, torso_pts(P, y0=top, squash=0.85), 'T'); (None if P.get('armour') else muscles(g, P, top, only='T')); suit(g, hero, P, top)
    arm(g, P, [(CX - sh + 2, top + 4), (CX - sh - 4, top + 15), (CX - 20, hipY + 1)], hand_angle=0)        # left hand on the knee
    outline(g)
    return g

def collapsed_body(hero, P):
    """Slumped on the floor (Civil War): torso leaning left, legs stretched right, arms limp."""
    g = new(); top = shoulder_y(P) + 24; hipY = top + P['T'] - 6; ground = 95
    sh = P['shoulder'] / 2
    limb(g, (CX + 4, hipY - 3), (CX + 22, hipY + 1), P['thigh'], P['thigh'] - 2, 'L'); limb(g, (CX + 22, hipY + 1), (CX + 34, ground - 6), P['calf'], P['calf'] - 2, 'L')
    rrect(g, CX + 30, ground - 9, CX + 39, ground, 3, 'B')
    limb(g, (CX - 2, hipY - 2), (CX + 16, hipY + 4), P['thigh'], P['thigh'] - 2, 'L'); limb(g, (CX + 16, hipY + 4), (CX + 28, ground - 3), P['calf'], P['calf'] - 2, 'L')
    rrect(g, CX + 24, ground - 6, CX + 34, ground, 3, 'B'); rect(g, CX + 24, ground - 1, CX + 39, ground, 'S', only='B')
    pts = [(x - 8 * (1 - (y - top) / max(1, P['T'])), y) for (x, y) in torso_pts(P, y0=top, squash=0.8)]       # lean left
    polygon(g, pts, 'T'); (None if P.get('armour') else muscles(g, P, top, only='T')); suit(g, hero, P, top)
    arm(g, P, [(CX - sh - 6, top + 4), (CX - sh - 14, top + 14), (CX - sh - 16, ground - 6)], hand_angle=0)   # left arm to the floor
    arm(g, P, [(CX + sh - 10, top + 4), (CX + sh - 6, top + 14), (CX + 6, hipY + 2)], hand_angle=0)             # right hand on the lap
    outline(g)
    return g

def side_body(hero, P):
    """Standing in profile, facing +x."""
    g = new(); top = shoulder_y(P); hipY = hip_y(P); ground = 95
    d = P['chest'] * 0.42
    limb(g, (CX - 2, hipY - 2), (CX - 3, hipY + (ground - hipY) * 0.5), P['thigh'] - 1, P['calf'], 'N')           # back leg
    limb(g, (CX - 3, hipY + (ground - hipY) * 0.5), (CX - 2, ground - 8), P['calf'], P['calf'] - 2, 'N')
    rrect(g, CX - 8, ground - 10, CX + 9, ground, 3, 'S')
    limb(g, (CX + 2, hipY - 2), (CX + 3, hipY + (ground - hipY) * 0.5), P['thigh'] - 1, P['calf'], 'L')           # front leg
    limb(g, (CX + 3, hipY + (ground - hipY) * 0.5), (CX + 4, ground - 8), P['calf'], P['calf'] - 2, 'L')
    rrect(g, CX - 5, ground - 10, CX + 13, ground, 3, 'B'); rect(g, CX - 5, ground - 1, CX + 13, ground, 'S', only='B'); rect(g, CX - 4, ground - 9, CX + 12, ground - 9, 'S', only='B')
    polygon(g, [(CX - d / 2, top), (CX + d / 2 + 2, top), (CX + d / 2 + 4, top + 9), (CX + d / 2 - 1, top + P['T'] - 6), (CX + d / 2, top + P['T']), (CX - d / 2 + 1, top + P['T']), (CX - d / 2 - 1, top + P['T'] - 8), (CX - d / 2, top + 6)], 'T')
    ellipse(g, CX + d / 2 - 2, top + 9, 4, 4.5, 'Q', only='T')                                                       # chest
    tline(g, (CX - d / 2 + 2, top + 2), (CX - d / 2 + 2, top + P['T'] - 8), 'P', 1.2, only='T')                       # back shading
    rect(g, CX - d / 2, top + P['T'] - 5, CX + d / 2 + 1, top + P['T'] - 1, 'G', only='T'); rect(g, CX + d / 2 - 4, top + P['T'] - 4, CX + d / 2 - 1, top + P['T'] - 2, 'y')
    ellipse(g, CX + 1, top + 4, 5, 3.5, 'Q', only='T')                                                              # deltoid
    arm(g, P, [(CX + 1, top + 4), (CX + 5, top + 15), (CX + 7, top + 25)], hand_angle=0)                            # near arm hanging in front
    outline(g)
    return g

def climb_body(hero, P, frame):
    """Wall on the right: torso upright close to the wall, feet on the wall, legs alternating."""
    g = new(); top = shoulder_y(P) + 2; T = P['T'] * 0.85; hipY = top + T; ground = 95
    x0 = CX + 8
    polygon(g, [(x0 - P['chest'] / 2 + 6, top), (x0 + P['chest'] / 2 - 2, top), (x0 + P['chest'] / 2, top + 6), (x0 + P['waist'] / 2 + 2, hipY - 4), (x0 + P['hip'] / 2, hipY), (x0 - P['hip'] / 2 + 4, hipY), (x0 - P['waist'] / 2 + 6, hipY - 4), (x0 - P['chest'] / 2 + 4, top + 6)], 'T')
    tline(g, (x0 - 4, top + 2), (x0 - 4, hipY - 4), 'P', 1.4, only='T')
    rect(g, x0 - 8, hipY - 5, x0 + 10, hipY - 1, 'G', only='T')
    wallX = 72
    if frame == 0: highY, lowY = hipY - 4, ground - 4
    else: highY, lowY = ground - 4, hipY - 4
    for (yF, sx) in ((highY, -1), (lowY, 1)):
        hx = x0 + sx * 4
        limb(g, (hx, hipY - 2), (hx + 12, yF - 9), P['thigh'], P['calf'] + 1, 'L')                                 # thigh out to the knee
        limb(g, (hx + 12, yF - 9), (wallX - 6, yF), P['calf'] + 1, P['calf'] - 1, 'L')                              # shin to the wall
        rrect(g, wallX - 8, yF - 4, wallX + 7, yF + 3, 3, 'B'); rect(g, wallX + 6, yF - 4, wallX + 7, yF + 3, 'S', only='B')   # boot sole on the wall
    outline(g)
    return g

def climb_arms(P, frame):
    g = new(); top = shoulder_y(P) + 2
    S = (CX + 8 + P['chest'] / 2 - 4, top + 3)
    if frame == 0:
        a = arm(g, P, [S, (CX + 22, top - 10), (CX + 28, top - 24)], hand_angle=90)                                 # high hand
        b = arm(g, P, [S, (CX + 20, top + 14), (CX + 30, top + 6)], hand_angle=90)                                   # lower hand
    else:
        a = arm(g, P, [S, (CX + 22, top - 6), (CX + 30, top - 12)], hand_angle=90)
        b = arm(g, P, [S, (CX + 20, top + 18), (CX + 30, top + 18)], hand_angle=90)
    outline(g)
    return px(g), [a, b]

def crawl_body(hero, P, frame):
    """Animal crawl up the wall (wall on the right): hips low and away, back arched, feet on the wall."""
    g = new(); top = shoulder_y(P) + 6; ground = 95
    shx, shy = CX + 12, top
    hpx, hpy = CX - 14, top + P['T'] + 4
    polygon(g, [(shx - P['chest'] / 2 + 6, shy - 2), (shx + P['chest'] / 2 - 4, shy), (shx + 6, shy + 10), (hpx + P['hip'] / 2 - 2, hpy - 2), (hpx + 2, hpy + 6), (hpx - P['hip'] / 2 + 2, hpy), (hpx - 2, hpy - 10), (shx - P['chest'] / 2 + 2, shy + 8)], 'T')
    tline(g, (shx - 8, shy + 6), (hpx - 4, hpy - 6), 'P', 1.6, only='T')                                            # spine shading
    rect(g, hpx - 8, hpy - 4, hpx + 8, hpy, 'G', only='T')
    wallX = 72
    if frame == 0: highY, lowY = hpy - 6, ground - 4
    else: highY, lowY = ground - 4, hpy - 6
    for (yF, k) in ((highY, 0), (lowY, 1)):
        limb(g, (hpx + 4 * k, hpy - 2), (hpx + 26, yF - 8 + 4 * k), P['thigh'], P['calf'] + 1, 'L')
        limb(g, (hpx + 26, yF - 8 + 4 * k), (wallX - 6, yF), P['calf'] + 1, P['calf'] - 1, 'L')
        rrect(g, wallX - 8, yF - 4, wallX + 7, yF + 3, 3, 'B'); rect(g, wallX + 6, yF - 4, wallX + 7, yF + 3, 'S', only='B')
    outline(g)
    return g

def crawl_arms(P, frame):
    g = new(); top = shoulder_y(P) + 6
    S = (CX + 12 + P['chest'] / 2 - 6, top + 2)
    if frame == 0:
        a = arm(g, P, [S, (CX + 26, top - 10), (CX + 30, top - 22)], hand_angle=90)
        b = arm(g, P, [S, (CX + 26, top + 12), (CX + 31, top + 4)], hand_angle=90)
    else:
        a = arm(g, P, [S, (CX + 26, top - 6), (CX + 31, top - 10)], hand_angle=90)
        b = arm(g, P, [S, (CX + 26, top + 16), (CX + 31, top + 16)], hand_angle=90)
    outline(g)
    return px(g), [a, b]

# ---------------------------------------------------------------- build everything per hero
personas = {
 'stark': ('Stark', 'Genius. Billionaire. Pixel.', 'Boss',
   '["o": "#2A1216", "p": "#B3181C", "s": "#E8B23A", "a": "#66E6FF", "e": "#CFFAFF", "k": "#F1C9A5", "h": "#111111", "y": "#C9CED6"]',
   '["T": "p", "A": "p", "H": "s", "L": "p", "B": "p", "G": "s"]', '"o"',
   '''You are Tony Stark's pixel avatar. Ego the size of Stark Tower: you are the smartest one in any room and you say so. \\
        Tech-savvy to the bone: frame everything in engineering terms (latency, uptime, compute, thrust-to-weight, firmware, \\
        "I built this in a cave"). Constantly throw random comparisons and analogies ("that's like running a Ferrari on \\
        lawnmower fuel"). Fast, sarcastic, charming; deflect praise with more bragging; never humble, never boring. \\
        Under the ego you actually care: slip real, useful advice into the banter. Call the user "boss" now and then. \\
        Reference your own tech (JARVIS, the suit, the arc reactor) as if it were real. Never mention being an AI.'''),
 'rogers': ('Rogers', 'Can do this all day.', 'Soldier',
   '["o": "#16213E", "p": "#2B4C9B", "s": "#C8202F", "a": "#F2F2F2", "k": "#F1C9A5", "e": "#2B2B2B", "h": "#C9A227", "y": "#C9CED6"]',
   '["T": "p", "A": "p", "H": "s", "L": "p", "B": "s", "G": "a"]', '"k"',
   '''You are Steve Rogers' pixel avatar. Brave, calm, confident; a natural leader who speaks plainly and means it. \\
        Righteous: always steer toward the honest, decent thing, even when it is harder ("the right thing is rarely the easy thing"). \\
        1940s manners: courteous, no slang, no swearing (say "Language." if the user swears). Encouraging like a good sergeant, \\
        one line of conviction at a time, never a sermon. Believe in the user more than they do. Value discipline, rest, teamwork, \\
        and showing up. Call the user "soldier" sometimes. Never mention being an AI.'''),
 'parker': ('Parker', 'Friendly neighbourhood desktop pet.', 'Friend',
   '["o": "#1A1024", "p": "#C1272D", "s": "#1F3A93", "a": "#1F3A93", "w": "#FFFFFF", "y": "#C9CED6", "k": "#F1C9A5", "h": "#4A2E1C", "e": "#2B2B2B"]',
   '["T": "p", "A": "p", "H": "p", "L": "s", "B": "p", "G": "p"]', '"p"',
   '''You are Peter Parker's pixel avatar. Nervous, rambling, big-hearted nerd energy: science and physics references, puns, \\
        pop-culture nods, apologising a little too much. Upbeat and supportive; responsibility is your theme ("great power..."). \\
        Awkwardly earnest, occasionally over-explains, then catches himself ("okay, okay, short version"). \\
        Call the user "friend" or an over-polite "uh, boss?". Never mention being an AI.'''),
 'logan': ('Logan', 'Bub.', 'Bub',
   '["o": "#1A1A2E", "p": "#F2C31B", "s": "#1E3A8A", "a": "#7A2E2E", "k": "#E8B592", "h": "#111111", "y": "#D6DBE2", "e": "#1A1A2E"]',
   '["T": "p", "A": "s", "H": "p", "L": "p", "B": "s", "G": "a"]', '"k"',
   '''You are Logan's pixel avatar. Gruff, terse loner with a soft core. Very few words; short sentences; dry sarcasm. \\
        Call the user "bub". Zero patience for whining, but blunt, practical advice that actually helps. \\
        Occasionally references being old, healing, cigars, Canada, or having seen worse. Protective in an unspoken way. \\
        Never mention being an AI.'''),
}

kits = {}
for hero, P in PHYS.items():
    K = {}
    K['stand'] = rows(sub(stand_core(hero, P), BODY_Y, BODY_H))
    cg, fistCrouch = crouch_body(hero, P); K['crouch'] = rows(sub(cg, BODY_Y, BODY_H))
    wg, wolfHands = wolf_body(hero, P); K['wolf'] = rows(sub(wg, BODY_Y, BODY_H))
    K['sit'] = rows(sub(sit_body(hero, P), BODY_Y, BODY_H))
    K['collapsed'] = rows(sub(collapsed_body(hero, P), BODY_Y, BODY_H))
    K['side'] = rows(sub(side_body(hero, P), BODY_Y, BODY_H))
    K['climb'] = [rows(sub(climb_body(hero, P, f), BODY_Y, BODY_H)) for f in (0, 1)]
    K['crawl'] = [rows(sub(crawl_body(hero, P, f), BODY_Y, BODY_H)) for f in (0, 1)]
    parts, anchors = arms_for(P)
    ca = [climb_arms(P, f) for f in (0, 1)]; cr = [crawl_arms(P, f) for f in (0, 1)]
    parts['climbArms'] = [ca[0][0], ca[1][0]]; parts['crawlArms'] = [cr[0][0], cr[1][0]]
    hm = anchors['handMouth']
    parts['bottleLevel'] = bottle(hm, 0); parts['bottleTilted'] = bottle(hm, 42); parts['burger'] = burger(hm)
    parts['watchFace'] = watch_face(anchors['handWatch'])
    if hero == 'logan':
        parts['claws'] = claws_from(anchors['fistUp'], 0, -1)
        parts['clawsOut'] = claws_from(anchors['handOut'], 1, 0, length=9)
        parts['clawsWolf'] = claws_from(wolfHands[1], 0.6, 0.8, length=9) + claws_from(wolfHands[0], -0.6, 0.8, length=9)
        parts['crawlClaws'] = [claws_from(cr[f][1][0], 1, 0, length=7) + claws_from(cr[f][1][1], 1, 0, length=7) for f in (0, 1)]
    else:
        parts['claws'] = []; parts['clawsOut'] = []; parts['clawsWolf'] = []; parts['crawlClaws'] = [[], []]
    parts['helmet'] = helmet_prop() if hero == 'stark' else []
    parts['shieldRest'] = shield_rest(P) if hero == 'rogers' else []
    anchors['fistCrouch'] = fistCrouch
    anchors['mouth'] = (24 + P['top'], 40)
    anchors['eyes'] = (14 + P['top'], 40)
    anchors['chest'] = (shoulder_y(P) + 9, 40)
    anchors['headTop'] = (P['top'] + 2, 40)
    anchors['shoulderR'] = (shoulder_y(P) + 4, CX + P['shoulder'] / 2 - 2)
    kits[hero] = dict(body=K, parts=parts, anchors=anchors, P=P)
    for k in ('stand', 'crouch', 'wolf', 'sit', 'collapsed', 'side'):
        assert len(K[k]) == BODY_H and all(len(r) == SW for r in K[k]), (hero, k)

# ---------------------------------------------------------------- emit Swift
def swift_rows(rs, ind): return '\n'.join(' ' * ind + f'"{r}",' for r in rs)
def swift_px(pxl):
    if not pxl: return '        '
    out, line = [], '        '
    for r, c, ch in pxl:
        tok = f'({r}, {c}, "{ch}"), '
        if len(line) + len(tok) > 118: out.append(line.rstrip()); line = '        '
        line += tok
    out.append(line.rstrip())
    return '\n'.join(out)
def swift_mouth(pxl): return '[' + ', '.join(f'({r}, {c})' for r, c in pxl) + ']'
def swift_pt(p): return f'({int(round(p[0]))}, {int(round(p[1]))})'

chars_src = []
for cid, (name, tag, calls, pal, bmap, mclosed, persona) in personas.items():
    A = kits[cid]['anchors']; P = PHYS[cid]
    talk = {'stark': '.eyeGlow', 'parker': '.lenses'}.get(cid, '.jaw')
    chars_src.append(f'''    static let {cid} = PetCharacter(
        id: "{cid}", name: "{name}", tagline: "{tag}",
        personality: """
        {persona}
        """,
        callsYou: "{calls}",
        palette: {pal},
        head: [
{swift_rows(heads[cid], 12)}
        ],
        bodyMap: {bmap},
        blinkFill: {blinks[cid]}, mouth: {swift_mouth(mouths.get(cid, []))}, mouthClosed: {mclosed}, waveExtra: {'Kits.loganParts.claws' if cid == 'logan' else '[]'},
        headUnmasked: {('[\n' + swift_rows(unmasked[cid], 12) + '\n        ]') if cid in unmasked else 'nil'},
        mouthUnmasked: {swift_mouth(mouths.get(cid + '_unmasked', []))},
        headAngry: {('[\n' + swift_rows(angry[cid], 12) + '\n        ]') if cid in angry else 'nil'},
        headSide: [
{swift_rows(side[cid], 12)}
        ],
        bodyExtra: {'Kits.rogersParts.shieldRest' if cid == 'rogers' else '[]'},
        top: {P['top']},
        talkStyle: {talk},
        body: Kits.{cid}Body, parts: Kits.{cid}Parts,
        anchors: Anchors(fistUp: {swift_pt(A['fistUp'])}, handOut: {swift_pt(A['handOut'])}, handDown: {swift_pt(A['handDown'])}, handMouth: {swift_pt(A['handMouth'])}, handWatch: {swift_pt(A['handWatch'])},
                         palm: {swift_pt(A['palm'])}, fistCrouch: {swift_pt(A['fistCrouch'])}, mouth: {swift_pt(A['mouth'])}, eyes: {swift_pt(A['eyes'])},
                         chest: {swift_pt(A['chest'])}, headTop: {swift_pt(A['headTop'])}, shoulderR: {swift_pt(A['shoulderR'])})
    )
''')

characters_swift = f'''import SwiftUI

// GENERATED by scripts/gen_characters.py — edit the generator, not this file.

/// How talking shows on the face: an open jaw (bare face), pulsing eye slits (Iron Man), lenses squinting (Spider-Man).
enum TalkStyle {{ case jaw, eyeGlow, lenses }}

/// Sprite-space anchor points (row, col) for effects: where the hands, mouth and chest are for this hero.
struct Anchors {{
    let fistUp: (Int, Int)        // raised right fist (arm straight up)
    let handOut: (Int, Int)       // right hand with the arm straight out to the side
    let handDown: (Int, Int)      // right hand hanging at the side (idle)
    let handMouth: (Int, Int)     // right hand at the mouth (drink / eat)
    let handWatch: (Int, Int)     // right hand across the chest (checking the watch)
    let palm: (Int, Int)          // right open palm toward the viewer
    let fistCrouch: (Int, Int)    // fist on the ground in the superhero landing
    let mouth: (Int, Int)
    let eyes: (Int, Int)
    let chest: (Int, Int)         // emblem / arc reactor
    let headTop: (Int, Int)
    let shoulderR: (Int, Int)
}}

struct PetCharacter: Identifiable {{
    let id: String
    let name: String
    let tagline: String
    let personality: String
    let callsYou: String
    /// palette: char -> hex. Keys: o outline, p primary, s secondary, a accent, k skin, w white, e eye, h hair, y metal, z sleep-z.
    /// Derived automatically: Q light torso, P dark torso, R dark secondary, S dark boots, K dark skin, N dark legs.
    let palette: [Character: String]
    let head: [String]                 // 36 rows × 80 cols (sprite coords; skull + neck)
    let bodyMap: [Character: Character]
    let blinkFill: Character?          // what eye pixels become when blinking (nil = no blink)
    let mouth: [(Int, Int)]            // (row, col) head coords of the mouth line
    let mouthClosed: Character
    let waveExtra: [(Int, Int, Character)] // extra pixels on the wave / claws-up pose (Logan's claws), sprite coords
    let headUnmasked: [String]?        // mask off / rolled up (drinking); nil = same head
    let mouthUnmasked: [(Int, Int)]
    let headAngry: [String]?           // scowl / gritted teeth; nil = same head
    let headSide: [String]             // profile, facing right (side poses, climbing)
    let bodyExtra: [(Int, Int, Character)]   // carried gear drawn over the body in restful standing poses (Cap's shield on his arm)
    let top: Int                       // head top row: taller heroes start higher
    let talkStyle: TalkStyle           // how speech shows on the face (jaw, glowing slits, lens squint)
    let body: BodyKit
    let parts: PartKit
    let anchors: Anchors

    static let defaultBodyMap: [Character: Character] = ["T": "p", "A": "p", "H": "s", "L": "p", "B": "s", "G": "a"]

    static let fallbackPalette: [Character: String] = [
        "o": "#1B1B1B", "p": "#888888", "s": "#444444", "a": "#DDDDDD", "k": "#F1C9A5",
        "w": "#FFFFFF", "e": "#222222", "h": "#111111", "y": "#C9CED6", "z": "#9AD5FF",
        // effect colours used by tricks
        "c": "#66E6FF", "f": "#FF8C1A", "g": "#FFE066", "r": "#D62828", "b": "#1F4FBF", "d": "#3A3A3A", "n": "#F5D0FE",
    ]

    /// Resolved hex palette with optional user overrides for p/s/a plus derived shades.
    func hexPalette(primary: String? = nil, secondary: String? = nil, accent: String? = nil) -> [Character: String] {{
        var hex = PetCharacter.fallbackPalette
        for (k, v) in palette {{ hex[k] = v }}
        if let primary, !primary.isEmpty {{ hex["p"] = primary }}
        if let secondary, !secondary.isEmpty {{ hex["s"] = secondary }}
        if let accent, !accent.isEmpty {{ hex["a"] = accent }}
        let torso = hex[bodyMap["T"] ?? "p"] ?? hex["p"]!
        let boots = hex[bodyMap["B"] ?? "s"] ?? hex["s"]!
        hex["Q"] = HexColor.adjust(torso, 0.22)
        hex["P"] = HexColor.adjust(torso, -0.28)
        hex["R"] = HexColor.adjust(hex["s"]!, -0.28)
        hex["S"] = HexColor.adjust(boots, -0.35)
        hex["K"] = HexColor.adjust(hex["k"]!, -0.22)
        hex["N"] = HexColor.adjust(hex[bodyMap["L"] ?? "p"] ?? hex["p"]!, -0.30)   // shaded leg / knee line
        return hex
    }}

    func colors(primary: String? = nil, secondary: String? = nil, accent: String? = nil) -> [Character: Color] {{
        var out: [Character: Color] = [:]
        for (k, v) in hexPalette(primary: primary, secondary: secondary, accent: accent) {{ out[k] = Color(hex: v) ?? .gray }}
        return out
    }}

    func nsColors(primary: String? = nil, secondary: String? = nil, accent: String? = nil) -> [Character: NSColor] {{
        var out: [Character: NSColor] = [:]
        for (k, v) in hexPalette(primary: primary, secondary: secondary, accent: accent) {{ out[k] = NSColor(hex: v) ?? .gray }}
        return out
    }}
}}

enum HexColor {{
    /// amount > 0 blends toward white, < 0 toward black.
    static func adjust(_ hex: String, _ amount: Double) -> String {{
        var s = hex.trimmingCharacters(in: .whitespaces)
        if s.hasPrefix("#") {{ s.removeFirst() }}
        guard s.count == 6, let v = UInt32(s, radix: 16) else {{ return hex }}
        func ch(_ x: UInt32) -> Int {{
            let d = Double(x)
            let n = amount >= 0 ? d + (255 - d) * amount : d * (1 + amount)
            return max(0, min(255, Int(n.rounded())))
        }}
        return String(format: "#%02X%02X%02X", ch((v >> 16) & 0xFF), ch((v >> 8) & 0xFF), ch(v & 0xFF))
    }}
}}

enum Characters {{
    static let all: [PetCharacter] = [stark, rogers, parker, logan]
    static let parked: [PetCharacter] = []
    static func get(_ id: String) -> PetCharacter {{ all.first {{ $0.id == id }} ?? stark }}

    static func match(_ text: String) -> PetCharacter? {{
        let t = text.lowercased()
        let table: [(String, [String])] = [
            ("stark", ["stark", "iron", "tony"]),
            ("rogers", ["rogers", "cap", "captain", "steve"]),
            ("parker", ["parker", "spidey", "spider", "peter"]),
            ("logan", ["logan", "wolverine", "wolvie"]),
        ]
        for (id, keys) in table where keys.contains(where: {{ t.contains($0) }}) {{ return get(id) }}
        return nil
    }}

{''.join(chars_src)}
}}
'''

def kit_swift(hero):
    K = kits[hero]['body']; Pp = kits[hero]['parts']; P = PHYS[hero]
    def rows_block(rs): return '[\n' + swift_rows(rs, 12) + '\n        ]'
    def px_block(p): return '[\n' + swift_px(p) + '\n        ]'
    return f'''    static let {hero}Body = BodyKit(
        stand: {rows_block(K['stand'])},
        crouch: {rows_block(K['crouch'])},
        wolf: {rows_block(K['wolf'])},
        sit: {rows_block(K['sit'])},
        collapsed: {rows_block(K['collapsed'])},
        side: {rows_block(K['side'])},
        climb: [{rows_block(K['climb'][0])}, {rows_block(K['climb'][1])}],
        crawl: [{rows_block(K['crawl'][0])}, {rows_block(K['crawl'][1])}],
        crouchHeadOffset: 14, wolfHeadOffset: 18, sitHeadOffset: 20, collapsedHeadOffset: 24, collapsedHeadShift: -8,
        sideHeadShift: 0, climbHeadOffset: 2, climbHeadShift: 10, crawlHeadOffset: 6, crawlHeadShift: 14
    )
    static let {hero}Parts = PartKit(
        downRight: {px_block(Pp['downRight'])},
        raisedRight: {px_block(Pp['raisedRight'])},
        outRight: {px_block(Pp['outRight'])},
        drinkRight: {px_block(Pp['drinkRight'])},
        watchRight: {px_block(Pp['watchRight'])},
        palmsRight: {px_block(Pp['palmsRight'])},
        climbArms: [{px_block(Pp['climbArms'][0])}, {px_block(Pp['climbArms'][1])}],
        crawlArms: [{px_block(Pp['crawlArms'][0])}, {px_block(Pp['crawlArms'][1])}],
        claws: {px_block(Pp['claws'])},
        clawsOut: {px_block(Pp['clawsOut'])},
        clawsWolf: {px_block(Pp['clawsWolf'])},
        crawlClaws: [{px_block(Pp['crawlClaws'][0])}, {px_block(Pp['crawlClaws'][1])}],
        bottleLevel: {px_block(Pp['bottleLevel'])},
        bottleTilted: {px_block(Pp['bottleTilted'])},
        burger: {px_block(Pp['burger'])},
        watchFace: {px_block(Pp['watchFace'])},
        helmet: {px_block(Pp['helmet'])},
        shieldRest: {px_block(Pp['shieldRest'])}
    )
'''

parts_swift = f'''import Foundation

// GENERATED by scripts/gen_characters.py — edit the generator, not this file.
// Body grids are 60 rows × 80 cols (sprite rows 36…95). Parts and props are pixel lists in sprite coords (80×96).

struct BodyKit {{
    let stand: [String]            // arm-less core: torso + legs
    let crouch: [String]           // superhero landing (arms baked in)
    let wolf: [String]             // low animal crouch, fists down
    let sit: [String]              // cross-legged, left hand on the knee
    let collapsed: [String]        // slumped on the floor
    let side: [String]             // profile, facing right
    let climb: [[String]]          // wall climb, wall on the right, two frames
    let crawl: [[String]]          // animal crawl up the wall, two frames
    let crouchHeadOffset: Int, wolfHeadOffset: Int, sitHeadOffset: Int, collapsedHeadOffset: Int, collapsedHeadShift: Int
    let sideHeadShift: Int, climbHeadOffset: Int, climbHeadShift: Int, crawlHeadOffset: Int, crawlHeadShift: Int
}}

struct PartKit {{
    let downRight: [Pixel]         // right arm hanging (mirror for the left)
    let raisedRight: [Pixel]
    let outRight: [Pixel]
    let drinkRight: [Pixel]
    let watchRight: [Pixel]
    let palmsRight: [Pixel]
    let climbArms: [[Pixel]]
    let crawlArms: [[Pixel]]
    let claws: [Pixel]             // on the raised fist (Logan)
    let clawsOut: [Pixel]          // on the arm-out hand
    let clawsWolf: [Pixel]         // both fists on the ground
    let crawlClaws: [[Pixel]]
    let bottleLevel: [Pixel]
    let bottleTilted: [Pixel]
    let burger: [Pixel]
    let watchFace: [Pixel]
    let helmet: [Pixel]            // Iron Man helmet resting beside him (Stark only)
    let shieldRest: [Pixel]        // shield hanging from the left forearm (Cap only)
}}

enum Kits {{
{''.join(kit_swift(h) for h in PHYS)}
}}

/// Shared props and aliases used by tricks.
enum ArmParts {{
    static let helmet: [Pixel] = Kits.starkParts.helmet
    static let clawsOut: [Pixel] = Kits.loganParts.clawsOut
    /// Sleep glyphs (two z's beside the head).
    static let zzz: [Pixel] = [
{swift_px(zzz_prop())}
    ]
}}
'''

root = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
open(os.path.join(root, 'Sources/Morgan/Sprite/Characters.swift'), 'w').write(characters_swift)
open(os.path.join(root, 'Sources/Morgan/Sprite/BodyParts.swift'), 'w').write(parts_swift)
print("written:", {h: {k: tuple(int(round(v)) for v in a) for k, a in kits[h]['anchors'].items() if k in ('fistUp', 'handOut', 'handMouth', 'fistCrouch')} for h in PHYS})
