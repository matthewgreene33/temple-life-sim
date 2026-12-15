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
NF = 6          # frames per animation row (cols in the sheet)
ANIMS = ('idle', 'move', 'bite', 'crush')
HEADS = ('blunt', 'viper', 'cobra', 'whip')
PATTERN_SETS = {
    'belly': ('belly_plates', 'belly_plain', 'belly_wide', 'belly_checker'),
    'stripes': ('stripes_bands', 'stripes_dorsal', 'stripes_diamond', 'stripes_rings', 'stripes_zigzag'),
    'spots': ('spots_blotch', 'spots_dots', 'spots_rosette', 'spots_speckle'),
}
DECALS = tuple(L for v in PATTERN_SETS.values() for L in v)
EYE_COUNTS = ('eyes_1', 'eyes_2', 'eyes_3', 'eyes_6')
HEAD_PARTS = ('horn', 'horns', 'mouth') + EYE_COUNTS
# back to front: body and its patterns, flames, spines, then each head and its own parts
ORDER = ['body', *DECALS, 'flames', 'spines'] + ['head_' + h for h in HEADS] + \
        [f'{part}__{h}' for h in HEADS for part in HEAD_PARTS]
EYES = tuple(f'{e}__{h}' for h in HEADS for e in EYE_COUNTS)
# optional parts are alternatives: each is hidden only by the body, and a head's parts by that head
CUT_BY = {L: ['body'] for L in ORDER[1:]}
for h in HEADS:
    for part in HEAD_PARTS:
        CUT_BY[f'{part}__{h}'] = ['body', 'head_' + h]
TAIL_N = 12      # spine points in the tail, before the coils
COIL_N = 50      # ... in the coils
TURNS = 2.6


def pose(anim, f):
    """Where the shared body is in one frame. Every layer is built on this same spine,
    so one pose animates every serpent, whatever its parts and colours."""
    t = f / NF
    ph = 2 * math.pi * t
    P = dict(sway=math.sin(ph), bob=0.0, head=V(0, 0, 0), tilt=0.0, breath=math.sin(ph) * 0.05,
             flick=0.0, gape=0.0, coil_shift=0.0, surge=0.0)
    if anim == 'idle':
        # a slow figure-eight with the head, the coils breathing, the tongue out twice
        P['sway'] = math.sin(ph)
        P['bob'] = math.sin(2 * ph) * 0.8
        P['flick'] = (0.0, 0.0, 1.0, 0.6, 0.0, 0.0)[f]
    elif anim == 'move':
        # slither: the coils open into an S along the ground and a wave runs down it
        P['sway'] = math.sin(ph) * 0.6
        P['bob'] = math.sin(2 * ph) * 0.5
        P['flick'] = (0.0, 0.0, 0.0, 0.8, 0.0, 0.0)[f]
    elif anim == 'crush':
        # crushing coils: the body rears and surges forward, the coils swell and squeeze
        P['sway'] = (0.0, 0.0, 0.2, 0.0, -0.2, 0.0)[f]
        P['head'] = (V(0, 5, -4), V(0, 11, -7), V(0, 4, 5), V(0, -12, 12), V(0, -8, 9), V(0, 0, 1))[f]
        P['tilt'] = (-0.1, -0.35, 0.3, 0.9, 0.6, 0.1)[f]
        P['gape'] = (0.0, 0.2, 0.6, 0.3, 0.1, 0.0)[f]
        P['breath'] = (0.12, 0.25, 0.0, -0.22, -0.12, 0.03)[f]
        P['coil_shift'] = (0.0, -2.0, 1.5, 4.5, 3.0, 0.8)[f]
        P['surge'] = (0.0, -3.0, 3.0, 8.0, 5.0, 1.0)[f]
    else:
        # bite: draw back, hold, lunge with jaws open, recoil, settle
        P['sway'] = (0.0, -0.3, -0.2, 0.0, 0.2, 0.1)[f]
        P['head'] = (V(0, 2.5, -5), V(0, 4.0, -8), V(0, -2, 6), V(0, -7, 15), V(0, -3, 7), V(0, 1, -2))[f]
        P['tilt'] = (-0.15, -0.3, 0.25, 0.55, 0.3, 0.0)[f]
        P['gape'] = (0.2, 0.6, 1.0, 1.0, 0.4, 0.0)[f]
        P['breath'] = (0.06, 0.09, 0.0, -0.03, 0.0, 0.03)[f]
        P['coil_shift'] = (0.0, -0.6, 0.6, 1.4, 0.8, 0.2)[f]
    return P


def slither(P, p):
    """The moving body: same number of spine points as the coiled one, laid out as an
    S-curve along the ground with a travelling wave, then the same raised neck."""
    pts = []
    n = TAIL_N + COIL_N
    L = 34.0
    for i in range(n):
        t = i / (n - 1)
        z = -L + L * t + 2
        amp = 6.5 * (0.35 + 0.65 * (1 - t) ** 0.7) * min(1.0, t * 6 + 0.2)
        w = t * 2.6 * math.pi - p
        x = amp * math.sin(w)
        # the body lifts in low humps where it pushes off, so the wave reads from the side too
        hump = 2.6 * max(0.0, math.sin(w + math.pi / 2)) ** 2 * min(1.0, t * 4)
        rad = 0.6 + 2.9 * min(1.0, t / 0.2) ** 1.2 if t < 0.2 else 3.5 + 1.7 * min(1.0, (t - 0.2) * 2.5)
        pts.append((V(x, rad * 0.85 + hump, z), rad))
    p0 = pts[-1][0]
    p1 = p0 + V(0, 0, 6)
    p2 = V(p0[0] * 0.5, 9, p0[2] + 9)
    p3 = V(0, 17 + P['bob'], p0[2] + 14)
    n2 = 20
    for i in range(1, n2 + 1):
        t = i / n2
        q = ((1 - t) ** 3) * p0 + 3 * ((1 - t) ** 2) * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3
        q = q + V(P['sway'] * 2.0 * t * t, 0, 0)
        pts.append((q, 5.4 - 1.6 * t))
    return pts


def spine(anim, frame):
    P = pose(anim, frame)
    sway = P['sway']
    p = 2 * math.pi * frame / NF
    if anim == 'move':
        return slither(P, p), P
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
        rad = (3.5 + 1.7 * min(1.0, t * 2.5)) * (1 + P['breath'] * math.sin(t * 9 + p))
        lift = 5.3 * t * TURNS
        r = r + P['coil_shift'] * t
        pts.append((V(r * math.cos(a), rad * 0.85 + lift, r * math.sin(a) * 0.8 - 2 + P['surge'] * t), rad))
    p0 = pts[-1][0]
    p1 = p0 + (pts[-1][0] - pts[-2][0]) / np.linalg.norm(pts[-1][0] - pts[-2][0]) * 8
    p2 = V(-7, 30, -3 + P['surge']) + P['head'] * 0.45
    p3 = V(0, 41 + P['bob'], 3 + P['surge']) + P['head']
    n2 = 20
    for i in range(1, n2 + 1):
        t = i / n2
        q = ((1 - t) ** 3) * p0 + 3 * ((1 - t) ** 2) * t * p1 + 3 * (1 - t) * t * t * p2 + t ** 3 * p3
        q = q + V(sway * 3.0 * t * t, 0, 0)
        pts.append((q, 5.4 - 1.6 * t))
    return pts, P


def model(anim, frame):
    pts, P = spine(anim, frame)
    sway = P['sway']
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
    tangents = np.array([(lambda d: d / (np.linalg.norm(d) + 1e-6))(pts[min(i + 1, len(pts) - 1)][0] - pts[max(i - 1, 0)][0])
                         for i in range(len(pts))])

    def frame_at(p):
        """Body coordinates of surface points: s along the body (0 tail, 1 head),
        theta around it (0 on top of the back, +-pi on the belly). Patterns use
        these, so they ride along with the body when it moves."""
        d = ((p[:, None, :] - centres[None]) ** 2).sum(-1)
        k = d.argmin(1)
        rel = p - centres[k]
        rel /= np.linalg.norm(rel, axis=1, keepdims=True) + 1e-6
        v = ventral[k]
        tang = tangents[k]
        side = np.cross(tang, v)
        theta = np.arctan2((rel * side).sum(1), -(rel * v).sum(1))
        return k, s_param[k], theta

    def scales(p, n, li):
        k, s, th = frame_at(p)
        a = s * 140
        b = th * 4
        dia = np.sin(a + b) * np.sin(a - b)
        return li * (1 - 0.12 * (dia > 0.3))

    def tri(x):
        return 2 * np.abs(2 * (x - np.floor(x + 0.5))) - 1

    def hash2(a, b):
        return np.modf(np.sin(a * 12.9898 + b * 78.233) * 43758.5453)[0] % 1.0

    BELLY_EDGE = 2.2   # |theta| beyond this is the belly
    def pat(fn):
        def run(p, n, li):
            k, s, th = frame_at(p)
            keep, dark = fn(s, th)
            out = np.where(dark, li * 0.84, li)
            return np.where(keep, out, -1.0)
        return run

    PATTERNS = {
        # belly: where the pale underside reaches, and how it is cut
        'belly_plates': lambda s, th: (np.abs(th) > BELLY_EDGE, np.sin(s * 260) < -0.6),
        'belly_plain': lambda s, th: (np.abs(th) > BELLY_EDGE - 0.1, np.zeros_like(s, bool)),
        'belly_wide': lambda s, th: (np.abs(th) > 1.45, np.abs(th) < 1.75),
        'belly_checker': lambda s, th: (np.abs(th) > BELLY_EDGE,
                                        ((np.floor(s * 110) + (th > 0)) % 2) == 0),
        # stripes: markings on the back and sides
        'stripes_bands': lambda s, th: ((np.abs(th) < 1.7) & (np.sin(s * 75) > 0.35), np.zeros_like(s, bool)),
        'stripes_dorsal': lambda s, th: (np.abs(th) < 0.42, np.abs(th) < 0.14),
        'stripes_diamond': lambda s, th: ((lambda u: (u > 0.5) & (u < 0.95))(np.abs(np.modf(s * 34)[0] - 0.5) * 2 + np.abs(th) / 1.5)
                                          & (np.abs(th) < 1.6), np.zeros_like(s, bool)),
        'stripes_rings': lambda s, th: ((np.modf(s * 42)[0] < 0.2) & (np.abs(th) < BELLY_EDGE + 0.2), np.zeros_like(s, bool)),
        'stripes_zigzag': lambda s, th: (np.abs(np.abs(th) - (0.55 + 0.4 * tri(s * 46))) < 0.24, np.zeros_like(s, bool)),
        # spots: marks dotted along the flanks
        'spots_blotch': lambda s, th: ((np.abs(th) > 0.5) & (np.abs(th) < 2.1)
                                       & (np.sin(s * 55 + 1.3 * np.sin(th * 3)) * np.sin(th * 2.6 + 0.8) > 0.42),
                                       np.zeros_like(s, bool)),
        'spots_dots': lambda s, th: (((np.modf(s * 70 + 0.5 * (np.floor(th * 2.2) % 2))[0] - 0.5) ** 2
                                     + (np.modf(th * 2.2)[0] - 0.5) ** 2 < 0.075) & (np.abs(th) < 2.0),
                                     np.zeros_like(s, bool)),
        'spots_rosette': lambda s, th: ((lambda r2: (r2 > 0.05) & (r2 < 0.16))(
                                        (np.modf(s * 40 + 0.5 * (np.floor(th * 1.4) % 2))[0] - 0.5) ** 2
                                        + (np.modf(th * 1.4)[0] - 0.5) ** 2) & (np.abs(th) < 2.0),
                                        np.zeros_like(s, bool)),
        'spots_speckle': lambda s, th: ((hash2(np.floor(s * 260), np.floor(th * 9)) > 0.83) & (np.abs(th) < 2.2),
                                        np.zeros_like(s, bool)),
    }
    derive = {L: ('body', pat(fn)) for L, fn in PATTERNS.items()}

    prims = {L: [] for L in ORDER}
    for i in range(len(pts) - 1):
        (a, ra), (b, rb) = pts[i], pts[i + 1]
        prims['body'].append(C('body', a, b, ra, rb, blend=0.6, shade=scales))

    # ---- heads: four shapes, each its own layer, each with its own spots for parts
    neck_end = pts[-1][0]
    hc = neck_end + V(sway * 0.6, 2.2, 3.4)
    fwd = V(0, -0.42 - P['tilt'], 1); fwd /= np.linalg.norm(fwd)
    gape = P['gape']

    def at(x, y, z):
        # a point on the skull, offset from the head's centre
        return hc + V(x, y, z)

    def fz(x, y, z):
        # a point along the snout, which tips down with the head
        return hc + fwd * z + V(x, y, 0)

    def lighter(p, n, li):
        return 15.0 + 0 * li   # jaw and chin: the lightest hide shade

    HEADSPEC = {
        'blunt': dict(shapes=[(at(0, 0, 0), (6.0, 4.0, 7.2)), (fz(0, -0.3, 5.6), (4.3, 2.8, 4.8)),
                              (at(3.0, 2.0, 1.6), (2.0, 1.3, 3.0)), (at(-3.0, 2.0, 1.6), (2.0, 1.3, 3.0))],
                      eye=(4.1, 1.5, 3.2, 1.35), horn=(0, 3.4, 0.6), horns=(2.6, 2.6, -0.5), tip=10.2, fang=(1.8, 8.0)),
        'viper': dict(shapes=[(at(0, 0, -0.6), (7.8, 3.6, 6.4)), (fz(0, -0.4, 5.2), (4.4, 2.5, 4.6)),
                              (at(4.9, -0.6, -1.4), (3.2, 2.8, 3.8)), (at(-4.9, -0.6, -1.4), (3.2, 2.8, 3.8)),
                              (at(3.9, 2.1, 2.2), (2.4, 1.1, 2.6)), (at(-3.9, 2.1, 2.2), (2.4, 1.1, 2.6))],
                      eye=(4.7, 1.4, 2.6, 1.3), horn=(0, 3.0, 0.4), horns=(3.5, 2.4, -1.2), tip=9.6, fang=(2.1, 7.6)),
        'cobra': dict(shapes=[(at(0, 0, 0), (5.2, 3.6, 6.4)), (fz(0, -0.3, 5.0), (3.8, 2.5, 4.2)),
                              (hc + V(0, -5.5, -4.6), (10.5, 8.0, 1.8)), (hc + V(0, -9.0, -4.0), (7.0, 5.5, 2.0))],
                      eye=(3.6, 1.4, 3.2, 1.25), horn=(0, 3.2, 0.4), horns=(2.4, 2.6, -0.6), tip=9.4, fang=(1.6, 7.4)),
        'whip': dict(shapes=[(at(0, 0, 0.5), (4.0, 3.2, 7.0)), (fz(0, -0.4, 7.2), (2.6, 2.0, 5.6))],
                     eye=(3.0, 1.5, 2.8, 1.15), horn=(0, 3.0, 0.0), horns=(2.0, 2.4, -1.0), tip=12.6, fang=(1.2, 10.2)),
    }
    eyes_out = []
    for h, sp in HEADSPEC.items():
        HL = 'head_' + h
        for c, r in sp['shapes']:
            prims[HL].append(E(HL, c, V(*r), blend=1.6, shade=scales))
        # the jaw drops when it opens
        jz = sp['tip'] * 0.36
        prims[HL].append(E(HL, fz(0, -2.9 - gape * 3.2, jz + gape * 1.2), V(sp['shapes'][1][1][0] * 0.95, 1.4, sp['tip'] * 0.55),
                           shade=lighter))
        # horns: one in the middle, or a pair swept back
        hx, hy, hz = sp['horn']
        b0 = at(hx, hy, hz); m0 = b0 + V(0, 3.6, -1.8); t0 = m0 + V(0, 1.6, -3.6)
        prims['horn__' + h] += [C('horn__' + h, b0, m0, 1.7, 1.05), C('horn__' + h, m0, t0, 1.05, 0.25)]
        px, py, pz = sp['horns']
        for sx in (1, -1):
            b1 = at(sx * px, py, pz); m1 = b1 + V(sx * 1.6, 3.2, -3.2); t1 = m1 + V(sx * 0.6, 1.4, -4.0)
            prims['horns__' + h] += [C('horns__' + h, b1, m1, 1.3, 0.9), C('horns__' + h, m1, t1, 0.9, 0.25)]
        # mouth: the red inside when open, the tongue when it flicks, and fangs
        ML = 'mouth__' + h
        if gape > 0.3:
            prims[ML].append(E(ML, fz(0, -2.6 - gape * 1.6, sp['tip'] * 0.53), V(3.0, 1.2 + gape * 1.3, 3.8), fixed=10))
        tl = 4.5 * P['flick']
        tip = fz(0, -1.4, sp['tip'])
        if tl > 0.5:
            fork = tip + fwd * tl
            prims[ML] += [C(ML, tip, fork, 0.45, 0.35, fixed=10),
                          C(ML, fork, fork + V(0.9, -0.3, 1.6), 0.3, 0.2, fixed=10),
                          C(ML, fork, fork + V(-0.9, -0.3, 1.6), 0.3, 0.2, fixed=10)]
        fx_, fang_z = sp['fang']
        for sx in (1, -1):
            f0 = fz(sx * fx_, -2.4, fang_z)
            prims[ML].append(C(ML, f0, f0 + V(0, -1.4 - gape * 1.6, 0.2 + gape * 0.6), 0.4 + gape * 0.15, 0.15, fixed=11))
        # eyes in four counts (slot 8 iris, 9 pupil slit)
        ex, ey, ez, er = sp['eye']

        def eye_shade(p, n, li, ec=None):
            rel = p - ec
            return np.where(np.abs(rel[:, 2] - 0.3) < 0.35, 19.0, 18.0)

        def add_eyes(L, spots_):
            for c, r in spots_:
                prims[L].append(S(L, c, r, shade=lambda p, n, li, ec=c: eye_shade(p, n, li, ec)))

        pair = [(at(ex, ey, ez), er), (at(-ex, ey, ez), er)]
        add_eyes('eyes_2__' + h, pair)
        add_eyes('eyes_1__' + h, [(at(0, ey + 0.7, ez + 1.2), er * 1.45)])
        add_eyes('eyes_3__' + h, pair + [(at(0, ey + 1.9, ez - 0.2), er * 0.75)])
        add_eyes('eyes_6__' + h, pair + [(at(sx * (ex - 0.4), ey + 1.2, ez - 2.0), er * 0.8) for sx in (1, -1)]
                 + [(at(sx * (ex - 1.0), ey + 1.8, ez - 4.1), er * 0.7) for sx in (1, -1)])
        if h == 'blunt':
            eyes_out = [c for c, r in pair]

    # spines (optional part): a crest down the back of the neck and the top coil
    for i in range(TAIL_N + COIL_N - 10, len(pts) - 1, 2):
        q, r = pts[i]
        d = -ventral[i]
        prims['spines'].append(C('spines', q + d * (r * 0.6), q + d * (r + 4.6), 1.45, 0.2))

    # flames (a material mark): tongues of fire licking up off the back, flickering per frame,
    # brightest at the tips. Drawn in a fire palette over whatever the hide is made of.
    def flame_shade(p, n, li, base=None, h=1.0):
        u = np.clip(np.linalg.norm(p - base, axis=1) / h, 0, 1)
        return 14.0 + np.clip(np.floor(u * 3.6), 0, 3) + 0.0 * li
    ph = 2 * math.pi * frame / NF
    for j, i in enumerate(range(TAIL_N + 4, len(pts) - 2, 3)):
        q, r = pts[i]
        d = -ventral[i]
        up = d * 0.55 + V(0, 0.45, 0)
        up /= np.linalg.norm(up)
        base = q + d * (r * 0.55)
        h = 8.0 + 3.5 * (0.5 + 0.5 * math.sin(j * 1.9 + ph * 2))
        wv = math.sin(j * 2.3 + ph)
        lean = V(wv * 1.4, 0, -1.6)
        m1 = base + up * (h * 0.38) + lean * 0.35 + V(-wv * 0.8, 0, 0)
        m2 = m1 + up * (h * 0.34) + lean * 0.4 + V(wv * 1.2, 0, 0)
        tip = m2 + up * (h * 0.28) + lean * 0.5
        sh = lambda p, n, li, b=base, hh=h: flame_shade(p, n, li, b, hh)
        prims['flames'] += [C('flames', base, m1, 2.4, 1.8, shade=sh), C('flames', m1, m2, 1.8, 0.9, shade=sh),
                            C('flames', m2, tip, 0.9, 0.1, shade=sh)]
    return prims, derive, eyes_out


def render_frame(facing, f, ss=2, anim='idle'):
    prims, derive, eyes = model(anim, f)
    cam = Camera(W, H, PIVOT, yaw=FACINGS[facing], pitch=24, scale=SCALE, ss=ss)
    allp = sum((prims[L] for L in ORDER), [])
    th = {L: 2 for L in ORDER[1:]}
    th.update({L: 1 for L in ORDER if L.startswith('mouth') or L.startswith('eyes')})
    return render_layers(allp, cam, ORDER, thresh=th, decals={L: 1 for L in DECALS}, cut_by=CUT_BY, derive=derive)


def _render_job(job):
    r, anim, facing, f = job
    return render_frame(facing, f, anim=anim)


def build(verbose=True, facings=None, frames=None):
    os.makedirs(OUT, exist_ok=True)
    rows = [(a, fc) for a in ANIMS for fc in FACINGS]
    sheets = {L: (np.zeros((len(rows) * H, NF * W), np.uint8), np.zeros((len(rows) * H, NF * W, 3))) for L in ORDER}
    emis = {e: np.zeros((len(rows) * H, NF * W), np.uint8) for e in EYES}
    jobs = [(r, anim, facing, f) for r, (anim, facing) in enumerate(rows) for f in range(NF)
            if (not facings or facing in facings) and (frames is None or f in frames)]
    from multiprocessing import Pool
    with Pool(min(4, os.cpu_count() or 1)) as pool:
        for (r, anim, facing, f), res in zip(jobs, pool.imap(_render_job, jobs)):
            for L, (idx, n, d) in res.items():
                si, sn = sheets[L]
                si[r * H:(r + 1) * H, f * W:(f + 1) * W] = idx
                sn[r * H:(r + 1) * H, f * W:(f + 1) * W] = n
                if L in emis:
                    emis[L][r * H:(r + 1) * H, f * W:(f + 1) * W] = np.where((idx == 8) | (idx == 9), 255, 0)
            if verbose:
                print('serpent', anim, facing, f, flush=True)
    for L, (si, sn) in sheets.items():
        Image.fromarray(index_to_grey(si)).save(os.path.join(OUT, f'{L}.png'))
        Image.fromarray(normal_to_rgb(sn, si > 0)).save(os.path.join(OUT, f'{L}_n.png'))
    for e, m in emis.items():
        Image.fromarray(m).save(os.path.join(OUT, f'{e}_e.png'))
    # drop sheets from earlier layouts (one head, one pattern each)
    keep = {f'{L}{x}.png' for L in ORDER for x in ('', '_n', '_e')} | {'sheet.json'}
    for old in os.listdir(OUT):
        if old not in keep and not old.endswith('.import') and old.endswith('.png'):
            os.remove(os.path.join(OUT, old))
            if os.path.exists(os.path.join(OUT, old + '.import')):
                os.remove(os.path.join(OUT, old + '.import'))

    def pal(L):
        base = L.split('__')[0]
        if base.startswith('head_') or base in ('body', 'flames'):
            return 'body'
        if base.startswith('belly'):
            return 'belly'
        if base.startswith('stripes') or base.startswith('spots'):
            return 'stripes'
        if base in ('spines', 'horn', 'horns'):
            return 'horns'
        return 'organics'
    json.dump(dict(cell=[W, H], pivot=list(PIVOT), cols=NF,
                   rows=[dict(anim=a, facing=fc, frames=NF, fps={'idle': 5, 'move': 10}.get(a, 12)) for a, fc in rows],
                   layers=ORDER, heads=list(HEADS), head_parts=list(HEAD_PARTS),
                   patterns={k: list(v) for k, v in PATTERN_SETS.items()}, eyes=list(EYE_COUNTS),
                   palette_layer={L: pal(L) for L in ORDER},
                   organics_slots={'8': 'eye', '9': 'pupil slit', '10': 'tongue', '11': 'fang'}),
              open(os.path.join(OUT, 'sheet.json'), 'w'), indent=1)


def quick(path='/tmp/serpent_quick.png', aspect='natural', layers=None):
    """Frame 0, down and left, all layers stacked, for checking the shape fast."""
    import palettes as P
    rows = P.beast_rows(aspect)
    pal_of = {'spots': 'stripes', 'flames': 'body', 'spines': 'horns', 'horn': 'horns', 'mouth': 'organics'}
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
