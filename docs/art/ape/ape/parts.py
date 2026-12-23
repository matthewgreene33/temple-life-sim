"""Parts: every slot builds its own SDF primitives from the joints and becomes its own layer.

A layer is (name, material slot, primitives). Add a part by writing one function and listing it in SLOTS.
"""
import numpy as np
import sdf3d as S

from .skeleton import V, unit, joints


class Layers:
    def __init__(self):
        self.d = {}

    def add(self, name, slot, prim):
        self.d.setdefault((name, slot), []).append(prim)

    def cone(self, name, slot, a, b, r1, r2=None, blend=0.0):
        self.add(name, slot, S.C(name, np.array(a, float), np.array(b, float), r1, r1 if r2 is None else r2, blend=blend))

    def ball(self, name, slot, c, r, blend=0.0):
        r = (r, r, r) if np.isscalar(r) else r
        self.add(name, slot, S.E(name, np.array(c, float), np.array(r, float), blend=blend))

    def chain(self, name, slot, pts, radii, blend=0.0):
        for i in range(len(pts) - 1):
            self.cone(name, slot, pts[i], pts[i + 1], radii[i], radii[i + 1], blend)

    def items(self):
        return [(n, s, p) for (n, s), p in self.d.items()]


# ------------------------------------------------------------------ the base body

def torso(L, j):
    b = j['b']
    L.ball('torso', 'coat', j['chest'], b['chest'], blend=5)
    L.ball('torso', 'coat', j['belly'], b['belly'], blend=7)
    L.ball('torso', 'coat', j['pelvis'], b['pelvis'], blend=7)
    L.ball('torso', 'coat', j['chest'] + V(0, b['chest'][1] * .72, -2), (b['shoulder'] * .65, b['shoulder'] * .45, b['chest'][2] * .6), blend=6)


def plate(L, j):
    """Bare breastbone, sitting just proud of the chest."""
    b = j['b']; c = b['chest']
    L.ball('plate', 'skin', j['chest'] + V(0, -c[1] * .2, c[2] * .8), (c[0] * .36, c[1] * .62, c[2] * .26))


def arms(L, j):
    r = j['b']['arm']
    for a in j['sides']:
        n = 'arm_l' if a['s'] > 0 else 'arm_r'
        sh, el, wr = a['shoulder'], a['elbow'], a['wrist']
        L.ball(n, 'coat', sh, r * 1.35, blend=4)
        L.chain(n, 'coat', [sh, el, wr], [r * 1.25, r * .9, r * .72], blend=2.5)
        for t in (0, .3, .6):                                             # forearm locks
            root = el + (wr - el) * t
            L.cone(n, 'coat', root, root + V(0, -1.9 * r * (1 - t * .5), -3) + unit(el - sh) * 3, r * .6, .5)


def legs(L, j):
    r = j['b']['leg']
    for a in j['sides']:
        n = 'leg_l' if a['s'] > 0 else 'leg_r'
        L.chain(n, 'coat', [a['hip'], a['knee'], a['ankle']], [r * 1.35, r * .95, r * .65], blend=2.5)


def hands(L, j):
    r = j['b']['arm']
    for a in j['sides']:
        n = 'hand_l' if a['s'] > 0 else 'hand_r'
        aim = a['aim']
        side = unit(np.cross(aim, V(0, 0, 1)) + V(.01, 0, 0)) * a['s']
        palm = a['wrist'] + aim * r * .7
        L.ball(n, 'skin', palm, r * .9, blend=1.5)
        # same primitive count and kinds for both grips, so materials stay pinned between poses
        open_hand = a['grip'] == 'open'
        for k in (-1.5, -.5, .5, 1.5):
            base = palm + side * k * r * .42 + aim * r * (.55 if open_hand else .5)
            L.cone(n, 'skin', base, base + aim * r * (1.35 if open_hand else .12), r * (.26 if open_hand else .34), r * (.2 if open_hand else .34),
                   blend=0 if open_hand else .6)
        root = palm - side * r * .8
        L.cone(n, 'skin', root, palm - side * r * (1.15 if open_hand else .45) + aim * r * (.8 if open_hand else .9), r * .3, r * .22)


def feet(L, j):
    r = j['b']['leg']
    for a in j['sides']:
        n = 'foot_l' if a['s'] > 0 else 'foot_r'
        d = unit(V(a['s'] * .25, -.7 if a['lifted'] else 0, 1))
        heel = a['ankle'] - V(0, r * .2, 0)
        L.ball(n, 'skin', heel + d * r * .55, (r * .75, r * .55, r * .95), blend=1)
        side = unit(np.cross(d, V(0, 1, 0)))
        for k in (-1, 0, 1):
            base = heel + d * r * 1.1 + side * k * r * .42
            L.cone(n, 'skin', base, base + d * r * .9 - V(0, r * .15, 0), r * .3, r * .22)


# ------------------------------------------------------------------ head

def _at(j):
    s = j['b']['head']; c = j['head']
    return (lambda x, y, z: c + V(x, y, z) * s), s, j['b']['face']


def skull(L, j):
    o, s, w = _at(j)
    L.ball('skull', 'coat', o(0, 2, -2), (11 * s, 11 * s, 10.5 * s), blend=2)
    for x in (-1, 1):
        L.ball('ears', 'skin', o(x * 11, 1, -1), (2.6 * s, 3.4 * s, 2 * s))
    for x in (-1, 1):                                                      # heavy brow, grown out of the skull
        L.cone('skull', 'coat', o(x * 6.6, 3.8, 6.2), o(x * 1.6, 4.6, 8.4), 1.5 * s, 2.0 * s, blend=2.5)


def face(L, j):
    o, s, w = _at(j)
    for x in (-1, 1):
        L.ball('face', 'skin', o(x * 3.6 * w, 1.4, 6), (5.2 * s * w, 5.4 * s, 4.2 * s), blend=2)
    L.ball('face', 'skin', o(0, -4.6, 8.2), (6.4 * s * w, 4.8 * s, 5.2 * s), blend=2.5)
    for x in (-3.4, 3.4):
        L.ball('eyes', 'eye', o(x * w, 1.7, 10.1), (1.9 * s, 1.5 * s, 1.0 * s))
        L.ball('features', 'ink', o(x * w * .93, 1.6, 11.1), (.8 * s, 1.1 * s, .6 * s))
    for x in (-1.5, 1.5):
        L.ball('features', 'ink', o(x, -2.7, 13.2), .8 * s)
    L.cone('features', 'ink', o(-4.2 * w, -4.9, 13.2), o(0, -4.5, 14.9), .6 * s)
    L.cone('features', 'ink', o(0, -4.5, 14.9), o(4.2 * w, -4.9, 13.2), .6 * s)


def fangs(L, j):
    o, s, w = _at(j)
    for x in (-1, 1):
        L.cone('fangs', 'tooth', o(x * 3 * w, -6.4, 12.6), o(x * 3.4 * w, -10.5, 12.4), 1.1 * s, .3)


def crest_tuft(L, j):
    o, s, _ = _at(j)
    for x, h in ((-3, 17), (1, 20), (5, 15)):
        L.cone('crest', 'mane', o(x * .6, 10, -1), o(x * 1.4, h, -7), 3.0 * s, .5)


def crest_ridge(L, j):
    o, s, _ = _at(j)
    L.chain('crest', 'mane', [o(0, 9, 5), o(0, 14, -2), o(0, 9, -10)], [3.5, 4.5, 3])


def face_ring(L, j):
    o, s, _ = _at(j)
    for x in (-1, 1):
        L.chain('face_hair', 'mane', [o(x * 1.5, 7, 8.6), o(x * 8, 5.5, 6.5), o(x * 9.5, -2, 5), o(x * 5, -9, 7)], [1.5, 1.8, 1.8, 1.3])
        L.cone('face_hair', 'mane', o(x * 9, 0, 1), o(x * 17, -5, -2), 3.6 * s, .5)


def elder_beard(L, j):
    o, s, _ = _at(j)
    for x in (-1, 1):
        L.chain('face_hair', 'mane', [o(x * 3, 5.5, 9), o(x * 11, 5, 9), o(x * 16, -7, 6)], [1.8, 1.4, .5])
        L.chain('face_hair', 'mane', [o(x * 3, -5, 12), o(x * 8, -9, 11), o(x * 9, -17, 9)], [1.6, 1.3, .5])
    for x, l in ((-4, 14), (0, 23), (4, 15)):
        L.cone('face_hair', 'mane', o(x * .7, -8, 9), o(x, -8 - l, 11), 3.3 * s, .5)


# ------------------------------------------------------------------ parts from real apes and monkeys

def cheek_pads(L, j):                                                      # orangutan
    o, s, w = _at(j)
    for x in (-1, 1):
        L.ball('cheeks', 'skin', o(x * 10 * w, -2, 4), (4.6 * s, 8.5 * s, 3 * s), blend=1)


def moustache(L, j):                                                       # emperor tamarin
    o, s, w = _at(j)
    for x in (-1, 1):
        L.chain('face_hair', 'mane', [o(x * 1.5, -5, 13), o(x * 11, -6, 11), o(x * 16, -13, 8), o(x * 14, -19, 8)], [2.2, 2.0, 1.2, .5])


def nose_snub(L, j):                                                       # golden snub-nosed monkey
    o, s, w = _at(j)
    L.cone('nose', 'skin', o(0, -3.4, 12.5), o(0, -1.2, 16), 2.2 * s, 1.0 * s)


def nose_long(L, j):                                                       # proboscis monkey
    o, s, w = _at(j)
    L.chain('nose', 'skin', [o(0, -1, 11), o(0, -4, 17), o(0, -12, 17)], [2.2 * s, 3.0 * s, 3.2 * s])


def saddle(L, j):                                                          # silverback
    c = j['chest']; rx, ry, rz = j['b']['chest']
    L.ball('saddle', 'saddle', c + V(0, ry * .1, -rz * .55), (rx * .78, ry * .8, rz * .62))


# ------------------------------------------------------------------ supernatural parts

def horns(L, j):
    o, s, _ = _at(j)
    for x in (-1, 1):
        L.chain('horns', 'horn', [o(x * 6, 9, 1), o(x * 13, 16, 0), o(x * 12, 24, 3), o(x * 8, 28, 6)], [3.0 * s, 2.3 * s, 1.4 * s, .4])


def third_eye(L, j):
    o, s, _ = _at(j)
    L.ball('third_eye', 'eye', o(0, 8, 9.4), (1.6 * s, 2.4 * s, 1.4 * s))
    L.ball('third_pupil', 'ink', o(0, 8, 11), (.6 * s, 1.5 * s, .6 * s))


def flame_mane(L, j):
    o, s, _ = _at(j)
    c = j['chest']; rx, ry, rz = j['b']['chest']
    for i, x in enumerate((-1, -.6, -.2, .2, .6, 1)):
        root = c + V(x * rx * .85, ry * (.75 - .25 * abs(x)), -rz * .55)
        h = 17 if i % 2 else 25
        L.chain('flames', 'flame', [root, root + V(x * 7, h * .55, -7), root + V(x * 4, h, -5)], [4.2, 2.6, .4], blend=1)
    for x, h in ((-7, 19), (0, 27), (7, 19)):
        L.chain('flame_crest', 'flame', [o(x * .7, 9, -3), o(x, h * .7, -6), o(x * .5, h, -3)], [3.4 * s, 2.0 * s, .4])


def extra_arms(L, j):
    """A second, lower pair that holds its own stance."""
    k = joints(j['body'], 'stand' if j['pose'] == 'stand' else 'horse')
    drop = V(0, -j['b']['chest'][1] * .55, -3)
    low = Layers()
    arms(low, k); hands(low, k)
    for (name, slot), prims in low.d.items():
        for p in prims:
            p.args = (p.args[0] + drop, p.args[1] + drop if p.kind == 'cone' else p.args[1], *p.args[2:])
            L.add(name.replace('_', '2_'), slot, p)


# ------------------------------------------------------------------ tail and growths

def tail_long(L, j):
    p = j['pelvis']
    L.chain('tail', 'coat', [p + V(0, -2, -8), p + V(-16, -12, -19), p + V(-28, -4, -21), p + V(-30, 10, -17)], [3.6, 3, 2.4, 1], blend=1)


def stone_growth(L, j):
    b = j['b']; c = j['chest']; k = b['shoulder'] / 25
    for x, y, z, r in ((-23, 23, -2, 6), (-17, 27, -8, 4.5), (-29, 16, -6, 4)):
        q = c + V(x, y, z) * k
        L.ball('growth', 'growth', q, (r * k, r * .8 * k, r * k))
        L.cone('growth', 'growth', q, q + V(-2, r * 1.6, -1) * k, r * .6 * k, .8)


# ------------------------------------------------------------------ accessories, one slot per area

def headband(L, j):
    o, s, _ = _at(j)
    L.chain('headband', 'cloth', [o(-10.5, 6, -2), o(-7, 7.5, 7), o(0, 7.5, 9.5), o(7, 7.5, 7), o(10.5, 6, -2)], [1.5] * 5)
    L.chain('headband', 'cloth', [o(9, 6, -6), o(14, 2, -11), o(15, -7, -12)], [1.8, 1.4, .6])


def beads(L, j):
    c = j['chest']; rx, ry, rz = j['b']['chest']
    for i in range(11):
        t = (i - 5) / 5
        L.ball('beads', 'trim', c + V(t * rx * .75, ry * (.62 - .7 * (1 - t * t)), rz * (.72 + .42 * (1 - t * t))), 2.4)


def sash(L, j):
    p = j['pelvis']; rx, ry, rz = j['b']['pelvis']; y = V(0, ry * .35, 0)
    ring = [p + y + V(np.sin(a) * rx * 1.04, 0, np.cos(a) * rz * 1.08) for a in np.linspace(0, 2 * np.pi, 13)]
    L.chain('sash', 'cloth', ring, [2.6] * 13)
    f = p + y + V(-rx * .45, 0, rz * 1.08)
    L.chain('sash', 'cloth', [f, f + V(-3, -12, 3), f + V(-1, -23, 4)], [2.4, 2.2, 1.6])
    L.ball('clasp', 'trim', f + V(2, 1, 1), 3)


def arm_rings(L, j):
    r = j['b']['arm']
    for a in j['sides']:
        d = unit(a['wrist'] - a['elbow'])
        for t in (9, 4.5):
            c = a['wrist'] - d * t
            L.cone('rings', 'trim', c - d * 1.2, c + d * 1.2, r * 1.08, r * 1.08)


def gourd(L, j):
    c = j['chest']; rx, ry, rz = j['b']['chest']
    g = c + V(rx * .5, -ry * .55, -rz - 5)
    L.ball('gourd', 'trim', g, 7.5, blend=1)
    L.ball('gourd', 'trim', g + V(0, 9, 0), 4.8, blend=2)
    L.cone('gourd_cord', 'cloth', g + V(0, 13, 0), c + V(-rx * .6, ry * .8, -rz * .5), 1.2)


def _grip(j):
    a = j['sides'][1]                                                     # the ape's left hand
    return a['wrist'] + a['aim'] * j['b']['arm'] * 1.0, a['aim']


def jian(L, j):
    g, aim = _grip(j)
    up = unit(V(-.45, 1, 0) if aim[1] > -.3 else V(-.2, .35, 1))
    side = unit(np.cross(up, V(0, 0, 1)))
    L.cone('hilt', 'cloth', g - up * 7, g + up * 5, 1.9)
    L.ball('pommel', 'trim', g - up * 9, 2.6)
    L.cone('guard', 'trim', g + up * 6 - side * 6.5, g + up * 6 + side * 6.5, 1.8)
    L.cone('blade', 'blade', g + up * 8, g + up * 44, 2.8, 1.9)
    L.cone('blade', 'blade', g + up * 44, g + up * 51, 1.9, .4)


def staff(L, j):
    g, aim = _grip(j)
    up = unit(V(-.3, 1, .15))
    a, z = g - up * min(32, max(g[1] - 2, 6)), g + up * 46
    L.cone('staff', 'blade', a, z, 2.1)
    for e, d in ((a, up), (z, -up)):
        L.cone('staff_caps', 'trim', e, e + d * 7, 2.8)


SLOTS = {
    'cheeks': {'none': None, 'pads': cheek_pads},
    'nose': {'flat': None, 'snub': nose_snub, 'long': nose_long},
    'saddle': {'none': None, 'silverback': saddle},
    'horns': {'none': None, 'curved': horns},
    'extra_eye': {'none': None, 'third': third_eye},
    'aura': {'none': None, 'flame_mane': flame_mane},
    'limbs': {'two_arms': None, 'four_arms': extra_arms},
    'plate': {'none': None, 'breastbone': plate},
    'crest': {'none': None, 'tuft': crest_tuft, 'ridge': crest_ridge},
    'face_hair': {'none': None, 'ring': face_ring, 'elder_beard': elder_beard, 'moustache': moustache},
    'mouth': {'closed': None, 'fangs': fangs},
    'tail': {'none': None, 'long': tail_long},
    'growth': {'none': None, 'stone': stone_growth},
    # accessory areas
    'head': {'none': None, 'headband': headband},
    'neck': {'none': None, 'beads': beads},
    'waist': {'none': None, 'sash': sash},
    'wrists': {'none': None, 'iron_rings': arm_rings},
    'back': {'none': None, 'gourd': gourd},
    'weapon': {'none': None, 'jian': jian, 'staff': staff},
}
BASE = (torso, legs, feet, arms, hands, skull, face)

# Everything not named here is natural: something a real ape, or a real monk, could have.
SUPERNATURAL = {'horns': {'curved'}, 'extra_eye': {'third'}, 'aura': {'flame_mane'}, 'limbs': {'four_arms'}, 'growth': {'stone'}}
