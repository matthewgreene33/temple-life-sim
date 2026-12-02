"""Great Beast base body: SERPENT (great-beasts.md §2a, §5).

Layers (back to front), all on one 96x96 canvas per frame:
  body        grey-index base (scale texture baked into shading)
  belly       decoration: pale ventral plates      (stackable, own palette)
  stripes     decoration: dorsal bands             (stackable, own palette)
  horns       part: a pair of swept-back horns     ("Horned" name word)
  organics    eyes, tongue, fangs in natural colours (slots 8..11)
  emission    mask of what glows in the dark (eyes; Burning adds the body)
Idle (4 frames: neck sway + tongue flick) in 4 facings, plus normal maps.
"""
import json, math, os
import numpy as np
from PIL import Image
from sdf3d import Camera, render_layers, index_to_grey, normal_to_rgb, C, E, S, K
V = lambda *a: np.array(a, float)

W = H = 96
PIVOT = (48, 88)
SCALE = 1.55
OUT = os.path.join(os.path.dirname(__file__), '..', 'generated', 'beasts', 'serpent')
FACINGS = {'down': 0, 'left': -90, 'right': 90, 'up': 180}
NF = 4
ORDER = ['body', 'belly', 'stripes', 'horns', 'organics']


def spine(frame):
    p = 2 * math.pi * frame / NF
    sway = math.sin(p)
    pts = []
    # ground coil, tail tip outermost
    n1 = 34
    for i in range(n1):
        t = i / (n1 - 1)
        a = -0.6 + t * 1.7 * 2 * math.pi
        r = 17 - 9.5 * t
        rad = 1.0 + 4.6 * min(1, t * 2.2)
        pts.append((V(r * math.cos(a), rad * 0.85, r * math.sin(a) * 0.8 - 2), rad))
    p0 = pts[-1][0]
    p1 = p0 + (pts[-1][0] - pts[-2][0]) / np.linalg.norm(pts[-1][0] - pts[-2][0]) * 8
    p2 = V(-7, 24, -3)
    p3 = V(0, 36, 3)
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
        if q[1] > 10:   # raised neck: belly faces forward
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

    prims = {L: [] for L in ORDER}
    for L, sh in (('body', scales), ('belly', belly), ('stripes', stripes)):
        for i in range(len(pts) - 1):
            (a, ra), (b, rb) = pts[i], pts[i + 1]
            prims[L].append(C(L, a, b, ra, rb, blend=0.6, shade=sh))
    # head: points along +z, slightly down; jaw; brow ridges
    neck_end = pts[-1][0]
    hc = neck_end + V(sway * 0.6, 2.2, 3.4)
    fwd = V(0, -0.42, 1); fwd /= np.linalg.norm(fwd)
    for L, sh in (('body', scales), ('belly', None), ('stripes', None)):
        if sh is None:
            continue
        prims[L] += [E(L, hc, V(6.0, 4.0, 7.2), blend=1.8, shade=sh),
                     E(L, hc + fwd * 5.6 + V(0, -0.3, 0), V(4.3, 2.8, 4.8), blend=1.4, shade=sh),
                     E(L, hc + V(3.0, 2.0, 1.6), V(2.0, 1.3, 3.0), blend=0.8),
                     E(L, hc + V(-3.0, 2.0, 1.6), V(2.0, 1.3, 3.0), blend=0.8)]
    # jaw / chin plate goes in belly colour
    prims['belly'].append(E('belly', hc + fwd * 3.6 + V(0, -2.9, 0), V(4.2, 1.4, 5.6)))
    # horns (optional part)
    for sx in (1, -1):
        base = hc + V(sx * 2.6, 2.6, -0.5)
        mid = base + V(sx * 1.6, 3.2, -3.2)
        tip = mid + V(sx * 0.6, 1.4, -4.0)
        prims['horns'] += [C('horns', base, mid, 1.3, 0.9), C('horns', mid, tip, 0.9, 0.25)]
    # organics: eyes (slot 8 iris, 9 pupil-slit), tongue (10), fangs (11)
    eyes = []
    for sx in (1, -1):
        ec = hc + V(sx * 4.1, 1.5, 3.2)
        eyes.append(ec)
        def eye_shade(p, n, li, ec=ec):
            rel = p - ec
            slit = np.abs(rel[:, 0] * 0 + rel[:, 2] * 0 + (rel[:, 1] * 0)) + np.abs(np.cross(rel, V(0, 1, 0))).sum(1)
            return np.where(np.abs(rel[:, 2] - 0.3) < 0.35, 19.0, 18.0)
        prims['organics'].append(S('organics', ec, 1.35, shade=eye_shade))
    flick = ph % (2 * math.pi) > math.pi * 0.9 and ph < math.pi * 1.6
    tip = hc + fwd * 10.2 + V(0, -1.4, 0)
    tl = 4.5 if flick else 0.0
    if tl:
        fork = tip + fwd * tl
        prims['organics'] += [C('organics', tip, fork, 0.45, 0.35, fixed=10),
                              C('organics', fork, fork + V(0.9, -0.3, 1.6), 0.3, 0.2, fixed=10),
                              C('organics', fork, fork + V(-0.9, -0.3, 1.6), 0.3, 0.2, fixed=10)]
    for sx in (1, -1):
        f0 = hc + fwd * 8.0 + V(sx * 1.8, -2.4, 0)
        prims['organics'].append(C('organics', f0, f0 + V(0, -1.4, 0.2), 0.4, 0.15, fixed=11))
    return prims, eyes


def build(verbose=True):
    os.makedirs(OUT, exist_ok=True)
    rows = list(FACINGS)
    sheets = {L: (np.zeros((len(rows) * H, NF * W), np.uint8), np.zeros((len(rows) * H, NF * W, 3))) for L in ORDER}
    emis = np.zeros((len(rows) * H, NF * W), np.uint8)
    for r, facing in enumerate(rows):
        for f in range(NF):
            prims, eyes = model(f)
            cam = Camera(W, H, PIVOT, yaw=FACINGS[facing], pitch=24, scale=SCALE, ss=2)
            allp = sum((prims[L] for L in ORDER), [])
            res = render_layers(allp, cam, ORDER, thresh={'organics': 1, 'belly': 2, 'stripes': 2, 'horns': 2},
                                decals={'belly': 1, 'stripes': 1})
            for L, (idx, n, d) in res.items():
                si, sn = sheets[L]
                si[r * H:(r + 1) * H, f * W:(f + 1) * W] = idx
                sn[r * H:(r + 1) * H, f * W:(f + 1) * W] = n
            oi = res['organics'][0] if 'organics' in res else None
            if oi is not None:
                emis[r * H:(r + 1) * H, f * W:(f + 1) * W] = np.where((oi == 8) | (oi == 9), 255, 0)
            if verbose:
                print('serpent', facing, f, flush=True)
    for L, (si, sn) in sheets.items():
        Image.fromarray(index_to_grey(si)).save(os.path.join(OUT, f'{L}.png'))
        Image.fromarray(normal_to_rgb(sn, si > 0)).save(os.path.join(OUT, f'{L}_n.png'))
    Image.fromarray(emis).save(os.path.join(OUT, 'organics_e.png'))
    json.dump(dict(cell=[W, H], pivot=list(PIVOT), cols=NF, rows=[dict(anim='idle', facing=f, frames=NF) for f in rows],
                   layers=ORDER, emission='organics_e.png',
                   organics_slots={'8': 'eye', '9': 'pupil slit', '10': 'tongue', '11': 'fang'}),
              open(os.path.join(OUT, 'sheet.json'), 'w'), indent=1)


if __name__ == '__main__':
    import time; t = time.time()
    build()
    print(time.time() - t)
