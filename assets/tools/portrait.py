"""Procedural portraits (96x96 head-and-shoulders), built from the SAME 3D
parts as the in-world sprite, so a disciple's portrait always matches their
sprite: same hairstyle, beard, robe, palette rows. Faces get a richer set of
pixel-drawn feature layers (eyes, brows, nose, mouth, extras), each with an
emotion set, stamped onto the 3D head (disciple-sprites.md §8).

Output per (body, head shape): assets/generated/portraits/<body>/<head>.png
(+ _n.png normal atlas) and <head>.json naming each 96x96 cell.
"""
import json, math, os, sys
import numpy as np
from PIL import Image
from sdf3d import Camera, render_layers, index_to_grey, normal_to_rgb
import disciple as D

PW = PH = 96
SCALE = 4.0
YAW = 12
PITCH = 6
HEAD_AT = (48, 46)
OUT = os.path.join(os.path.dirname(__file__), '..', 'generated', 'portraits')

EMOTIONS = ['neutral', 'happy', 'sad', 'angry', 'scared', 'smug', 'shocked', 'sleepy', 'sick']

# -- pixel templates (viewer's-left eye; mirrored for the right eye) --------
# o lash/pupil (8)  w white (9)  i iris (14)  h catchlight (15)  p pupil (8)
# s skin shadow (ramp 3)  S deep shadow (ramp 2)  l skin light (ramp 6)
# m lips (10)  d mouth inside (8)  b blush (11)  r brow (12)  R brow dark (13)
SLOT = {'o': 8, 'w': 9, 'i': 14, 'h': 15, 'p': 8, 's': 3, 'S': 2, 'l': 6,
        'm': 10, 'd': 8, 'b': 11, 'r': 12, 'R': 13, 'x': 1,
        'a': 8, 'c': 9, 'e': 10}   # a/c/e: face-mark palette slots (paint, cloth, bandage)

EYES = {
    'almond': ["..oooooo..",
               ".owiihiwoo",
               "o.wiippiw.",
               "...wiiw...",
               "...ssss..."],
    'round':  ["...oooo...",
               "..oiihio..",
               ".owiippiwo",
               ".owiiiiwo.",
               "..wwiiww..",
               "...ssss..."],
    'narrow': [".ooooooooo",
               "o.wiihpiwo",
               "...wiiw...",
               "...sss...."],
    'droopy': ["....ooooo.",
               "..oowiihoo",
               ".oowiippiw",
               "o...wiiw..",
               "....sss..."],
    'sharp':  ["oooooooo..",
               ".owiihiooo",
               "..wiippw..",
               "...www....",
               "....ss...."],
}
EYE_EMO = {
    'happy':   ["..........",
                "...oooo...",
                ".oo....oo.",
                "o........o"],
    'shocked': ["...oooo...",
                "..owwwwo..",
                ".owwwwwwo.",
                ".owwppwwo.",
                ".owwwwwwo.",
                "..owwwwo..",
                "...oooo..."],
}


def eye_template(kind, emo):
    base = EYES[kind]
    if emo == 'happy':
        return EYE_EMO['happy']
    if emo == 'shocked':
        return EYE_EMO['shocked']
    if emo == 'sleepy':      # heavy lid: top rows become lid shadow + lash
        w = len(base[0])
        return ['.' * w, '.' + 's' * (w - 2) + '.', '.' + 'o' * (w - 2) + '.'] + base[2:]
    if emo == 'sick':
        return [r.replace('h', 'i') for r in base] + ['..SSS...'[:len(base[0])]]
    if emo == 'angry':       # lash thickens toward the inner corner
        rows = [r for r in base]
        w = len(rows[0])
        return ['.' * (w - 4) + 'oooo'] + rows
    if emo == 'sad':
        rows = [r for r in base]
        w = len(rows[0])
        return ['.' * w] + rows[:-1] + ['..' + 's' * (w - 3) + '.']
    if emo == 'scared':
        return [r.replace('i', 'w', 1).replace('h', 'w') for r in base]
    if emo == 'smug':        # half lid
        w = len(base[0])
        return ['.' * w, '.' + 'o' * (w - 2) + '.'] + base[1:]
    return base


BROWS = {'thin': (1, 0.6), 'thick': (2, 0.6), 'straight': (2, 0.0), 'arched': (1, 1.4)}
BROW_EMO = {   # (lift, inner-end tilt (+ = inner end lower), extra arch)
    'neutral': (0, 0, 0), 'happy': (1, 0, 0.4), 'sad': (1, -2, 0), 'angry': (0, 2.4, -0.4),
    'scared': (2, -1.5, 0), 'smug': (0, 0.8, 0), 'shocked': (3, 0, 0.6), 'sleepy': (0, -0.5, 0),
    'sick': (0, -1, 0)}


def brow_pixels(kind, emo, length=10):
    th, arch = BROWS[kind]
    lift, tilt, earch = BROW_EMO[emo]
    out = []
    for i in range(length):
        t = i / (length - 1)                      # 0 = outer end, 1 = inner end
        y = -lift - (arch + earch) * math.sin(math.pi * t) + tilt * t
        yy = int(round(y))
        out.append((i, yy, 'R' if th == 2 else 'r'))
        if th == 2 and 0 < i < length - 1:
            out.append((i, yy + 1, 'r'))
    return out


MOUTHS = {
    'neutral': ["mmmmm"],
    'happy':   ["m....m",
                ".mddm.",
                "..mm.."],
    'sad':     ["..mm..",
                ".m..m.",
                "m....m"],
    'angry':   ["mmmmm",
                "mwwwm",
                "mmmmm"],
    'scared':  [".mmm.",
                "m.d.m",
                ".mmm."],
    'smug':    ["....m",
                "mmmm."],
    'shocked': [".mm.",
                "mddm",
                "mddm",
                ".mm."],
    'sleepy':  [".mm."],
    'sick':    [".mmm.",
                "m...m"],
}
NOSES = {
    'button':   [".s", "S."],
    'straight': ["l.", "s.", "s.", "SS"],
    'broad':    [".l.", ".s.", "S.S"],
    'hooked':   [".l", "ls", ".s", "SS"],
}
EXTRAS = {
    'blush':    {'cheek': ["b.b.b", ".b.b."]},
    'freckles': {'cheek': ["s..s", ".s..", "..s."]},
    'wrinkles': {'eye_out': ["s", ".s", "s"], 'cheek': ["S.", ".S", ".S"]},
    'mole':     {'cheek_r': ["S"]},
    'scar':     {'eye_r': ["..x", ".x.", "x..", ".x.", "x.."]},
}


# face marks in the mark palette (a = paint/scar, c = eyepatch cloth, e = bandage)
MARKS = {
    'scar':     [('eye_r', ["....aa", "...aa.", "..aa..", ".aa...", "aa...."])],
    'eyepatch': [('eye_r', [".cccccc.", "cccccccc", "cccccccc", "cccccccc", ".cccccc."]),
                 ('eye_r', ["........cc", ".......cc.", "......cc..", ".....cc...", "....cc...."])],
    'plaster':  [('cheek_l', ["eeeeeee", "eeecece", "eeeeeee", ".eeeee."][:3])],
    'dot':      [('between_brows', ["aa", "aa", "a."])],
    'stripes':  [('cheek', ["aaaa", "....", "aaaa", "....", "aaaa"])],
}


def make_body(shape, build, head):
    b = D.body_shape(shape, build)
    b['head'] = head
    return b


def camera_for(b, J):
    probe = Camera(PW, PH, (0, 0), yaw=YAW, pitch=PITCH, scale=SCALE, ss=1)
    hx, hy = J['head'] @ probe.right, J['head'] @ probe.up
    pivot = (HEAD_AT[0] - hx * SCALE, HEAD_AT[1] + hy * SCALE)
    return Camera(PW, PH, pivot, yaw=YAW, pitch=PITCH, scale=SCALE, ss=2)


def anchors(b, J, cam):
    """Projected pixel positions of face features on the 3D head."""
    hc, hr = J['head'], b['hr']
    kx, ky = D.head_k(b)[:2]

    def on_head(x, y):
        z = math.sqrt(max(0.1, (hr * 0.95) ** 2 * (1 - (x / (hr * 0.93 * kx)) ** 2 - (y / (hr * ky)) ** 2)))
        p = hc + D.V(x, y, z + 0.1)
        return (cam.pivot[0] + (p @ cam.right) * SCALE, cam.pivot[1] - (p @ cam.up) * SCALE)
    A = {}
    A['eye_l'] = on_head(-2.15, -0.6)      # viewer's left
    A['eye_r'] = on_head(2.15, -0.6)
    A['nose'] = on_head(0, -2.2)
    A['mouth'] = on_head(0, -3.75)
    A['cheek_l'] = on_head(-3.2, -2.6)
    A['cheek_r'] = on_head(3.2, -2.6)
    A['eye_out_l'] = on_head(-4.4, -0.6)
    A['eye_out_r'] = on_head(4.3, -0.6)
    return A


def stamp(idx, rows, cx, cy, mirror=False):
    h = len(rows); w = max(len(r) for r in rows)
    x0 = int(round(cx - w / 2)); y0 = int(round(cy - h / 2))
    for j, r in enumerate(rows):
        for i, ch in enumerate(r):
            if ch == '.':
                continue
            x = x0 + (w - 1 - i if mirror else i)
            y = y0 + j
            if 0 <= x < PW and 0 <= y < PH:
                idx[y, x] = SLOT[ch]


def decal_layer(base_idx, base_n, fill):
    idx = np.zeros((PH, PW), np.uint8)
    fill(idx)
    idx = np.where(base_idx > 0, idx, 0).astype(np.uint8)
    return idx, np.where(idx[..., None] > 0, base_n, 0)


def build(shape, build_, head, verbose=True):
    b = make_body(shape, build_, head)
    J = D.pose(b, 'idle', 0, 4)
    cam = camera_for(b, J)
    cells = []   # (name, idx, n)

    passes = []
    robes = list(D.ROBES)
    hairs = D.HAIRSTYLES
    beards = D.BEARDS
    for k in range(max(len(robes), len(hairs), len(beards))):
        ch = {'body': None, 'legwear': 'trousers'}
        if k < len(robes): ch['robe'] = robes[k]
        if k < len(hairs): ch['hair'] = hairs[k]
        if k < len(beards): ch['beard'] = beards[k]
        if k == 0: ch['sash'] = 'knot'
        passes.append(ch)
    from build_disciples import frame_prims
    import disciple_extras as X
    # extra head/neck parts: one variant each per pass, like robes/hair
    for k in range(len(passes)):
        for L in ('headwear', 'ornament', 'earring', 'neck'):
            if k < len(X.VARIANTS[L]):
                passes[k][L] = X.VARIANTS[L][k]
    order = ['body', 'legwear', 'robe', 'sash', 'beard', 'hair', 'neck', 'headwear', 'ornament', 'earring']
    body_idx = body_n = None
    for k, ch in enumerate(passes):
        prims = []
        for L in order:
            if L in ch:
                prims += frame_prims(b, J, L, ch[L])
        res = render_layers(prims, cam, order, thresh={'hair': 2, 'beard': 2, 'ornament': 2, 'earring': 2},
                            decals={'ornament': 1, 'earring': 1})
        for L, (idx, n, dpt) in res.items():
            if L == 'body':
                if k == 0:
                    body_idx, body_n = idx, n
                    cells.append(('body', idx, n))
                continue
            if L == 'legwear':
                continue
            if L == 'sash' and k == 0:
                cells.append(('sash_knot', idx, n))
                continue
            cells.append((f'{L}_{ch[L]}', idx, n))

    A = anchors(b, J, cam)
    for ek in EYES:
        for emo in EMOTIONS:
            t = eye_template(ek, emo)
            def f(idx, t=t):
                stamp(idx, t, *A['eye_l'])
                stamp(idx, t, *A['eye_r'], mirror=True)
            cells.append((f'eyes_{ek}_{emo}',) + decal_layer(body_idx, body_n, f))
    for bk in BROWS:
        for emo in EMOTIONS:
            px = brow_pixels(bk, emo)
            def f(idx, px=px):
                for side, mir in (('eye_l', False), ('eye_r', True)):
                    ex, ey = A[side]
                    for i, dy, chh in px:
                        x = int(round(ex + (4.5 - i if mir else i - 4.5)))
                        y = int(round(ey - 7 + dy))
                        if 0 <= x < PW and 0 <= y < PH:
                            idx[y, x] = SLOT[chh]
            cells.append((f'brows_{bk}_{emo}',) + decal_layer(body_idx, body_n, f))
    for emo in EMOTIONS:
        t = MOUTHS[emo]
        cells.append((f'mouth_{emo}',) + decal_layer(body_idx, body_n, lambda idx, t=t: stamp(idx, t, A['mouth'][0], A['mouth'][1] + 0.5)))
    for nk, t in NOSES.items():
        cells.append((f'nose_{nk}',) + decal_layer(body_idx, body_n, lambda idx, t=t: stamp(idx, t, A['nose'][0] + 0.5, A['nose'][1])))
    for xk, parts in EXTRAS.items():
        def f(idx, parts=parts):
            for where, t in parts.items():
                if where in ('cheek', 'eye_out'):
                    stamp(idx, t, *A[where + '_l'])
                    stamp(idx, t, *A[where + '_r'], mirror=True)
                else:
                    a = A[where.replace('_r', '_r').replace('eye_r', 'eye_r')]
                    stamp(idx, t, a[0] + (2 if where == 'cheek_r' else 3), a[1] + (2 if where == 'cheek_r' else 0))
        cells.append((f'extra_{xk}',) + decal_layer(body_idx, body_n, f))

    for mk, parts in MARKS.items():
        def f(idx, parts=parts):
            for where, t in parts:
                if where == 'between_brows':
                    x = (A['eye_l'][0] + A['eye_r'][0]) / 2
                    stamp(idx, t, x, A['eye_l'][1] - 9)
                elif where in ('cheek', 'eye'):
                    stamp(idx, t, *A[where + '_l'])
                    stamp(idx, t, *A[where + '_r'], mirror=True)
                else:
                    stamp(idx, t, A[where][0], A[where][1] - 1)
        cells.append((f'mark_{mk}',) + decal_layer(body_idx, body_n, f))

    # pack into an atlas, 12 cells per row
    per = 12
    rows = (len(cells) + per - 1) // per
    ai = np.zeros((rows * PH, per * PW), np.uint8)
    an = np.zeros((rows * PH, per * PW, 3))
    names = {}
    for i, (name, idx, n) in enumerate(cells):
        r, c = divmod(i, per)
        ai[r * PH:(r + 1) * PH, c * PW:(c + 1) * PW] = idx
        an[r * PH:(r + 1) * PH, c * PW:(c + 1) * PW] = n
        names[name] = [c * PW, r * PH]
    d = os.path.join(OUT, b['name'])
    os.makedirs(d, exist_ok=True)
    Image.fromarray(index_to_grey(ai)).save(os.path.join(d, f'{head}.png'))
    Image.fromarray(normal_to_rgb(an, ai > 0)).save(os.path.join(d, f'{head}_n.png'))
    with open(os.path.join(d, f'{head}.json'), 'w') as fh:
        json.dump(dict(cell=[PW, PH], layers=names, emotions=EMOTIONS,
                       eyes=list(EYES), brows=list(BROWS), noses=list(NOSES), extras=list(EXTRAS), marks=list(MARKS)), fh, indent=1)
    if verbose:
        print('portrait', b['name'], head, len(cells), 'cells', flush=True)
    return d


def build_all(procs=4):
    from multiprocessing import Pool
    jobs = [(s, g, h) for s in D.BASE_SHAPES for g in 'mf' for h in D.HEAD_SHAPES]
    with Pool(procs) as pool:
        pool.starmap(build, jobs)


if __name__ == '__main__':
    if len(sys.argv) > 1:
        build(sys.argv[1], sys.argv[2], sys.argv[3])
    else:
        build_all()
