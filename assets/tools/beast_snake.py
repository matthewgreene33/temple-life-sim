"""Great Beast base body: SERPENT (great-beasts.md §2a, §5).

Three coils piled on each other, with the tail tip trailing out of the bottom coil.

Layers (back to front), all on one 96x96 canvas per frame. Following the talk, the
game stacks whichever of these the beast has; each is recoloured by its own palette row:
  body        grey-index base (scale texture baked into shading)
  belly       decoration: pale ventral plates      (stackable, own palette)
  stripes     decoration: dorsal bands             (stackable, own palette)
  spots       decoration: leopard spots            (stackable, stripes palette)
  spines      part: a crest of spines down the neck ("Spined")
  horn        part: one horn                       ("Horned")
  horns       part: a pair of swept-back horns     (two horns: antlers, until they have art)
  mouth       organics: tongue and fangs (slots 10, 11), so stone and gold beasts look alive
  eyes_1/2/3/6  organics: the eyes, one layer per count (slots 8, 9); *_e.png glow masks
Optional parts are only hidden by the body, never by each other.
Idle (4 frames: neck sway + tongue flick) in 4 facings, plus normal maps.
"""
import json, math, os
import numpy as np
from PIL import Image
from sdf3d import Camera, render_layers, index_to_grey, normal_to_rgb, C, E, S, K
V = lambda *a: np.array(a, float)

W = H = 96
PIVOT = (48, 88)
SCALE = 1.4
OUT = os.path.join(os.path.dirname(__file__), '..', 'generated', 'beasts', 'serpent')
FACINGS = {'down': 0, 'left': -90, 'right': 90, 'up': 180}
NF = 4
ORDER = ['body', 'belly', 'stripes', 'spots', 'spines', 'horn', 'horns', 'mouth', 'eyes_1', 'eyes_2', 'eyes_3', 'eyes_6']
DECALS = ('belly', 'stripes', 'spots')
EYES = ('eyes_1', 'eyes_2', 'eyes_3', 'eyes_6')
CUT_BY = {L: ['body'] for L in ORDER[1:]}
TAIL_N = 12      # spine points in the tail, before the coils
COIL_N = 50      # ... in the coils
TURNS = 2.6


def spine(frame):
    p = 2 * math.pi * frame / NF
    sway = math.sin(p)
    pts = []
    # The tail tip trails out of the bottom coil towards the front right, then the body
    # winds 2.6 times inward and upward, each coil resting on the one below.
    a0 = 1.0
    r0 = 19.0
    for i in range(TAIL_N):
        t = i / TAIL_N
        a = a0 - 1.7 * (1 - t)
        r = r0 + 1.5 + 7.0 * (1 - t) ** 2.4
        curl = 0.0
        rad = 0.6 + 2.9 * t ** 1.2
        pts.append((V((r + curl) * math.cos(a), rad * 0.85, (r + curl) * math.sin(a) * 0.8 - 2), rad))
    for i in range(COIL_N):
        t = i / (COIL_N - 1)
        a = a0 + t * TURNS * 2 * math.pi
        r = r0 - 10.0 * t
        rad = 3.5 + 1.7 * min(1.0, t * 2.5)
        lift = 5.3 * t * TURNS
        pts.append((V(r * math.cos(a), rad * 0.85 + lift, r * math.sin(a) * 0.8 - 2), rad))
    p0 = pts[-1][0]
    p1 = p0 + (pts[-1][0] - pts[-2][0]) / np.linalg.norm(pts[-1][0] - pts[-2][0]) * 8
    p2 = V(-7, 30, -3)
    p3 = V(0, 41, 3)
    n2 = 20
    for i in range(1, n2 + 1):
        t = i / n2
        q = ((1 - t) ** 3) * p0 + 3 * ((1 - t) ** 2) * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3
        q = q + V(sway * 3.0 * t * t, 0, 0)
        pts.append((q, 5.4 - 1.6 * t))
    return pts, sway, p


def model(frame):
    pts, sway, ph = spine(frame)
    centres = np.array([q for q, r in pts])
    s_param = np.linspace(0, 1, len(pts))
    # ventral direction per spine point: down on the ground, forward when raised
    ventral = []
    for i, (q, r) in enumerate(pts):
        nxt = pts[min(i + 1, len(pts) - 1)][0] - pts[max(i - 1, 0)][0]
        tang = nxt / (np.linalg.norm(nxt) + 1e-6)
        down = V(0, -1, 0)
        v = down - tang * (down @ tang)
        if np.linalg.norm(v) < 0.3:
            v = V(0, 0, 1)
        if i >= TAIL_N + COIL_N:   # raised neck: belly faces forward
            v = v * 0.2 + V(0, 0, 1) * 0.8
        ventral.append(v / np.linalg.norm(v))
    ventral = np.array(ventral)

    def nearest(p):
        d = ((p[:, None, :] - centres[None]) ** 2).sum(-1)
        return d.argmin(1)

    def scales(p, n, li):
        k = nearest(p)
        s = s_param[k] * 140
        rel = p - centres[k]
        ang = np.arctan2(rel[:, 0], rel[:, 2]) * 4
        dia = (np.sin(s + ang) * np.sin(s - ang))
        return li * (1 - 0.12 * (dia > 0.3))

    def belly(p, n, li):
        k = nearest(p)
        rel = p - centres[k]
        rel /= np.linalg.norm(rel, axis=1, keepdims=True) + 1e-6
        ok = (rel * ventral[k]).sum(1) > 0.45
        plates = np.sin(s_param[k] * 260) > -0.6
        return np.where(ok, np.where(plates, li, li * 0.85), -1.0)

    def stripes(p, n, li):
        k = nearest(p)
        rel = p - centres[k]
        rel /= np.linalg.norm(rel, axis=1, keepdims=True) + 1e-6
        dorsal = (rel * ventral[k]).sum(1) < 0.1
        band = np.sin(s_param[k] * 75) > 0.35
        return np.where(dorsal & band, li, -1.0)

    def spots(p, n, li):
        k = nearest(p)
        rel = p - centres[k]
        rel /= np.linalg.norm(rel, axis=1, keepdims=True) + 1e-6
        side = (rel * ventral[k]).sum(1) < 0.3
        q = p * 0.95
        blob = np.sin(q[:, 0] + 0.7 * np.sin(q[:, 1] * 1.3)) * np.sin(q[:, 1] * 1.1 + 1.0) * np.sin(q[:, 2] + 2.0 + 0.6 * np.sin(q[:, 0]))
        return np.where(side & (blob > 0.32), li, -1.0)

    prims = {L: [] for L in ORDER}
    for L, sh in (('body', scales), ('belly', belly), ('stripes', stripes), ('spots', spots)):
        for i in range(len(pts) - 1):
            (a, ra), (b, rb) = pts[i], pts[i + 1]
            prims[L].append(C(L, a, b, ra, rb, blend=0.6, shade=sh))
    # head: points along +z, slightly down; jaw; brow ridges
    neck_end = pts[-1][0]
    hc = neck_end + V(sway * 0.6, 2.2, 3.4)
    fwd = V(0, -0.42, 1); fwd /= np.linalg.norm(fwd)
    for L, sh in (('body', scales), ('spots', spots)):
        prims[L] += [E(L, hc, V(6.0, 4.0, 7.2), blend=1.8, shade=sh),
                     E(L, hc + fwd * 5.6 + V(0, -0.3, 0), V(4.3, 2.8, 4.8), blend=1.4, shade=sh),
                     E(L, hc + V(3.0, 2.0, 1.6), V(2.0, 1.3, 3.0), blend=0.8),
                     E(L, hc + V(-3.0, 2.0, 1.6), V(2.0, 1.3, 3.0), blend=0.8)]
    # jaw / chin plate goes in belly colour
    prims['belly'].append(E('belly', hc + fwd * 3.6 + V(0, -2.9, 0), V(4.2, 1.4, 5.6)))
    # horns (optional parts): a pair, or one in the middle
    for sx in (1, -1):
        base = hc + V(sx * 2.6, 2.6, -0.5)
        mid = base + V(sx * 1.6, 3.2, -3.2)
        tip = mid + V(sx * 0.6, 1.4, -4.0)
        prims['horns'] += [C('horns', base, mid, 1.3, 0.9), C('horns', mid, tip, 0.9, 0.25)]
    base = hc + V(0, 3.4, 0.6)
    mid = base + V(0, 3.6, -1.8)
    tip = mid + V(0, 1.6, -3.6)
    prims['horn'] += [C('horn', base, mid, 1.7, 1.05), C('horn', mid, tip, 1.05, 0.25)]
    # spines (optional part): a crest down the back of the neck and the top coil
    for i in range(TAIL_N + COIL_N - 10, len(pts) - 1, 2):
        q, r = pts[i]
        d = -ventral[i]
        prims['spines'].append(C('spines', q + d * (r * 0.6), q + d * (r + 4.6), 1.45, 0.2))
    for k, off in enumerate((V(0, 4.0, -1.8), V(0, 3.0, -4.2))):
        prims['spines'].append(C('spines', hc + off * 0.8, hc + off * 1.5, 1.2, 0.2))
    # organics: eyes in four counts (slot 8 iris, 9 pupil slit), tongue (10) and fangs (11)
    def eye_shade(p, n, li, ec=None):
        rel = p - ec
        return np.where(np.abs(rel[:, 2] - 0.3) < 0.35, 19.0, 18.0)

    def add_eyes(L, spots_):
        for c, r in spots_:
            prims[L].append(S(L, c, r, shade=lambda p, n, li, ec=c: eye_shade(p, n, li, ec)))

    pair = [(hc + V(4.1, 1.5, 3.2), 1.35), (hc + V(-4.1, 1.5, 3.2), 1.35)]
    add_eyes('eyes_2', pair)
    add_eyes('eyes_1', [(hc + V(0, 2.2, 4.4), 2.0)])
    add_eyes('eyes_3', pair + [(hc + V(0, 3.4, 3.0), 1.0)])
    add_eyes('eyes_6', pair + [(hc + V(sx * 3.7, 2.7, 1.2), 1.1) for sx in (1, -1)]
             + [(hc + V(sx * 3.1, 3.3, -0.9), 0.95) for sx in (1, -1)])
    eyes = [c for c, r in pair]
    flick = ph % (2 * math.pi) > math.pi * 0.9 and ph < math.pi * 1.6
    tip = hc + fwd * 10.2 + V(0, -1.4, 0)
    tl = 4.5 if flick else 0.0
    if tl:
        fork = tip + fwd * tl
        prims['mouth'] += [C('mouth', tip, fork, 0.45, 0.35, fixed=10),
                           C('mouth', fork, fork + V(0.9, -0.3, 1.6), 0.3, 0.2, fixed=10),
                           C('mouth', fork, fork + V(-0.9, -0.3, 1.6), 0.3, 0.2, fixed=10)]
    for sx in (1, -1):
        f0 = hc + fwd * 8.0 + V(sx * 1.8, -2.4, 0)
        prims['mouth'].append(C('mouth', f0, f0 + V(0, -1.4, 0.2), 0.4, 0.15, fixed=11))
    return prims, eyes


def render_frame(facing, f, ss=2):
    prims, eyes = model(f)
    cam = Camera(W, H, PIVOT, yaw=FACINGS[facing], pitch=24, scale=SCALE, ss=ss)
    allp = sum((prims[L] for L in ORDER), [])
    th = {L: 2 for L in ORDER[1:]}
    th.update({'mouth': 1, **{e: 1 for e in EYES}})
    return render_layers(allp, cam, ORDER, thresh=th, decals={L: 1 for L in DECALS}, cut_by=CUT_BY)


def build(verbose=True, facings=None, frames=None):
    os.makedirs(OUT, exist_ok=True)
    rows = list(FACINGS)
    sheets = {L: (np.zeros((len(rows) * H, NF * W), np.uint8), np.zeros((len(rows) * H, NF * W, 3))) for L in ORDER}
    emis = {e: np.zeros((len(rows) * H, NF * W), np.uint8) for e in EYES}
    for r, facing in enumerate(rows):
        if facings and facing not in facings:
            continue
        for f in range(NF):
            if frames is not None and f not in frames:
                continue
            res = render_frame(facing, f)
            for L, (idx, n, d) in res.items():
                si, sn = sheets[L]
                si[r * H:(r + 1) * H, f * W:(f + 1) * W] = idx
                sn[r * H:(r + 1) * H, f * W:(f + 1) * W] = n
                if L in emis:
                    emis[L][r * H:(r + 1) * H, f * W:(f + 1) * W] = np.where((idx == 8) | (idx == 9), 255, 0)
            if verbose:
                print('serpent', facing, f, flush=True)
    for L, (si, sn) in sheets.items():
        Image.fromarray(index_to_grey(si)).save(os.path.join(OUT, f'{L}.png'))
        Image.fromarray(normal_to_rgb(sn, si > 0)).save(os.path.join(OUT, f'{L}_n.png'))
    for e, m in emis.items():
        Image.fromarray(m).save(os.path.join(OUT, f'{e}_e.png'))
    for old in ('organics.png', 'organics_n.png', 'organics_e.png'):
        if os.path.exists(os.path.join(OUT, old)):
            os.remove(os.path.join(OUT, old))
    json.dump(dict(cell=[W, H], pivot=list(PIVOT), cols=NF, rows=[dict(anim='idle', facing=f, frames=NF) for f in rows],
                   layers=ORDER, decorations=list(DECALS), eyes=list(EYES),
                   palette_layer={'body': 'body', 'belly': 'belly', 'stripes': 'stripes', 'spots': 'stripes',
                                  'spines': 'horns', 'horn': 'horns', 'horns': 'horns', 'mouth': 'organics',
                                  **{e: 'organics' for e in EYES}},
                   organics_slots={'8': 'eye', '9': 'pupil slit', '10': 'tongue', '11': 'fang'}),
              open(os.path.join(OUT, 'sheet.json'), 'w'), indent=1)


def quick(path='/tmp/serpent_quick.png', aspect='natural', layers=None):
    """Frame 0, down and left, all layers stacked, for checking the shape fast."""
    import palettes as P
    rows = P.beast_rows(aspect)
    pal_of = {'spots': 'stripes', 'spines': 'horns', 'horn': 'horns', 'mouth': 'organics'}
    tiles = []
    for facing in ('down', 'left'):
        res = render_frame(facing, 0, ss=2)
        out = np.zeros((H, W, 3), np.uint8) + np.array([46, 50, 58], np.uint8)
        for L in ORDER:
            if L not in res or (layers and L not in layers):
                continue
            idx = res[L][0]
            row = rows[pal_of.get(L, 'organics' if L.startswith('eyes') else L)][0]
            col = np.array([c[:3] for c in row], np.uint8)
            out = np.where((idx > 0)[..., None], col[idx], out)
        tiles.append(out)
    img = Image.fromarray(np.concatenate(tiles, 1)).resize((W * 2 * 4, H * 4), Image.NEAREST)
    img.save(path)
    return path
if __name__ == '__main__':
    import sys, time; t = time.time()
    if 'quick' in sys.argv:
        print(quick(layers=[a for a in sys.argv[2:]] or None))
    else:
        build()
    print(time.time() - t)
