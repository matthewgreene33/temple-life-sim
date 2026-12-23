"""Tiger anatomy. One function per part; everything hangs off a small skeleton (a stance), so any layer
combination animates without extra work.

x = screen right from the front, y = up, z = forward, ground y = 0. Head parts are written in head-local
coordinates (same axes, origin at the middle of the skull)."""
import numpy as np
from tortoise.anatomy import Frame, rx, ry, rz
from ape.anatomy import Sculpt, flow, unit, BACK

V = lambda *a: np.array(a, float)
I = np.eye(3)

# blend groups: parts in one group melt together, different groups keep a crisp edge
TORSO, HEAD, FACE, TAIL, EYES, JAW = 0, 1, 2, 14, 11, 12
EAR, EAR_IN, TAIL2, TUFT = 15, 16, 98, 97
MANE, HORN, BROW, TOOTH = 60, 70, 80, 90      # head extras; claws use paw group + 20
FORE = (4, 5)          # screen left (-x), screen right (+x) seen from the front
HIND = (6, 7)
FPAW = (8, 9)
HPAW = (10, 13)
EXTRA = 100

HEAD_SCALE = 1.1
EYE_AT, EYE_R = V(5.4, 1.6, 9.7), V(3.4, 2.7, 2.4)
HINGE = V(0, -5.0, -1.0)


def two_bone(root, tip, l1, l2, pole):
    """Where the middle joint goes. The tip is pulled in if it is out of reach."""
    d = tip - root
    n = np.linalg.norm(d)
    axis = d / n
    n = min(max(n, abs(l1 - l2) + .1), l1 + l2 - .1)
    tip = root + axis * n
    along = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
    bend = np.sqrt(max(0.0, l1 * l1 - along * along))
    side = pole - axis * (pole @ axis)
    return root + axis * along + unit(side) * bend, tip


# ------------------------------------------------------------------ builds (body shape)
BUILDS = {  # radii multipliers: chest, hips, belly; limb thickness, paw size
    'bengal': dict(chest=1.0, hips=1.0, belly=1.0, limb=1.0, paw=1.0, shag=1.0),
    'siberian': dict(chest=1.14, hips=1.08, belly=1.1, limb=1.14, paw=1.12, shag=1.5),
    'war_beast': dict(chest=1.25, hips=.98, belly=.94, limb=1.24, paw=1.22, shag=1.1),
    'lithe': dict(chest=.88, hips=.90, belly=.80, limb=.84, paw=.9, shag=.7),
    'old_master': dict(chest=1.02, hips=1.06, belly=1.24, limb=1.02, paw=1.06, shag=1.7),
}


# ------------------------------------------------------------------ species
# Each great cat is its own frame, not a recolour: body length and leg height move the skeleton, the rest
# thickens or thins the parts and reshapes the head. muzzle = (extra length, width, depth).
# Body, legs, skull and tail are separate layers, so a cheetah's legs can carry a lion's chest and a jaguar's head.
def _body(length=1.0, chest=1.0, hips=1.0, belly=1.0, hump=1.0):
    return dict(locals())


def _legs(height=1.0, limb=1.0, paw=1.0):
    return dict(locals())


def _skull(head=1.0, muzzle=(0, 1, 1), cheek=1.0):
    return dict(locals())


FRAMES_OF = {
    'tiger': _body(length=1.05),
    'lion': _body(chest=1.12, hips=.86, belly=.86, hump=1.15),
    'jaguar': _body(length=.88, chest=1.18, hips=1.15, belly=1.18, hump=1.05),
    'cougar': _body(length=1.1, chest=.84, hips=.98, belly=.76, hump=.8),
    'cheetah': _body(length=1.02, chest=.86, hips=.70, belly=.54, hump=.9),
}
LEGS = {
    'tiger': _legs(), 'lion': _legs(height=1.08, limb=1.08, paw=1.08), 'jaguar': _legs(height=.82, limb=1.28, paw=1.16),
    'cougar': _legs(height=1.02, limb=.88, paw=.95), 'cheetah': _legs(height=1.22, limb=.62, paw=.76),
}
SKULLS = {
    'tiger': _skull(), 'lion': _skull(head=1.04, muzzle=(2.6, 1.08, 1.2), cheek=.92),
    'jaguar': _skull(head=1.14, muzzle=(-.4, 1.2, 1.12), cheek=1.2), 'cougar': _skull(head=.86, muzzle=(-.8, .92, .95), cheek=.82),
    'cheetah': _skull(head=.78, muzzle=(-2.0, .9, .95), cheek=.8),
}
# length, thickness; then how the end is dressed
TAIL_SHAPES = {'long': (1.0, 1.0), 'thick': (1.25, 1.2), 'short': (.68, 1.1), 'slim': (1.2, .76), 'bushy': (1.0, 1.0),
               'tufted': (1.05, .68), 'twin': (1.0, 1.0), 'bob': (1.0, 1.0)}
# a species is only a starting set of parts; every one of them can be swapped
NATURE = {
    'tiger': dict(body='tiger', legs='tiger', skull='tiger', coat='bengal', pattern='tiger', ears='round', tail='long', mane='none', ruff='bengal', eyes='amber'),
    'lion': dict(body='lion', legs='lion', skull='lion', coat='lion', pattern='plain', ears='round', tail='tufted', mane='lion', ruff='smooth', eyes='copper'),
    'jaguar': dict(body='jaguar', legs='jaguar', skull='jaguar', coat='jaguar', pattern='rosettes', ears='small', tail='short', mane='none', ruff='smooth', eyes='gold'),
    'cougar': dict(body='cougar', legs='cougar', skull='cougar', coat='cougar', pattern='plain', ears='round', tail='thick', mane='none', ruff='smooth', eyes='green'),
    'cheetah': dict(body='cheetah', legs='cheetah', skull='cheetah', coat='cheetah', pattern='spots', ears='small', tail='slim', mane='none', ruff='smooth', eyes='copper'),
}


def shaped(st, L, H, tail_len):
    """The stance stretched to a body length and leg height. Paws stay on the ground."""
    tall = lambda v: V(v[0], v[1] * H if v[1] > 6 else v[1], v[2] * L)
    out = dict(st)
    for k in ('pelvis', 'belly', 'chest', 'hump', 'neck', 'head'):
        out[k] = tall(st[k])
    out['fore'] = [tall(v) for v in st['fore']]
    out['hind'] = [tall(v) for v in st['hind']]
    out['tail'] = [v * tail_len for v in st['tail']]
    out['height'] = H
    return out


# ------------------------------------------------------------------ parts
def torso(S, st, B):
    pel, belly, chest, hump, neck = (st[k] for k in ('pelvis', 'belly', 'chest', 'hump', 'neck'))
    c, h, b = B['chest'], B['hips'], B['belly']
    S.ball('fur', TORSO, chest, (16.5 * c, 17.5 * c, 16 * c), amp=.45)
    S.ball('fur', TORSO, hump, (12.5 * c, 10.5 * c * B['hump'], 13 * c), blend=7, amp=.45)
    S.ball('fur', TORSO, belly, (12.5 * b, 13 * b, 18), blend=8, amp=.45)
    S.ball('fur', TORSO, pel, (13.5 * h, 14 * h, 15), blend=8, amp=.45)
    S.cone('fur', TORSO, chest + V(0, 2, 4), neck, 14.5 * c, 11.5, blend=6, amp=.45)
    S.cone('fur', TORSO, neck, st['head'] + V(0, -2, -5), 11.5, 10.0, blend=4, amp=.45)
    for x in (-1, 1):
        S.ball('fur', TORSO, hump + V(x * 8.5 * c, -1.5, 1), (7.5, 8, 9), blend=3.5, amp=.45)                # shoulder blades
        S.ball('fur', TORSO, pel + V(x * 7 * h, 2, -3), (8.5 * h, 10 * h, 10), blend=4, amp=.45)             # haunches
    # chest bib and belly fringe: a ragged edge is what makes it read as fur and not rubber
    for k, x in enumerate((-8, -3, 3, 8)):
        root = chest + V(x * c, -9 * c, 12 * c)
        S.cone('fur', TORSO, root, root + V(x * .2, -7 - (k in (1, 2)) * 3, 1) * B['shag'], 4.0, .4, blend=2, amp=.3)
    for k, t in enumerate((.15, .42, .7, .95)):
        p = belly + (chest - belly) * t
        r = (13 * b) * (1 - t) + 17 * c * t
        root = p + V(0, -r + 2.5, 0)
        S.cone('fur', TORSO, root, root + V(0, -5.5, -4.5) * B['shag'], 3.6, .4, blend=2, amp=.3)


def leg(S, st, i, B, front):
    """Front and hind legs. Fixed bone lengths, so a paw can be put anywhere and the leg follows."""
    side = -1 if i == 0 else 1
    m = V(side, 1, 1)
    k, p = B['limb'], B['paw']
    if front:
        grp, paw_grp = FORE[i], FPAW[i]
        sh = (st['chest'] + V(side * 12 * B['chest'], 1, 3) * 1.0)
        foot, lift = st['fore'][i] * m, st['fore_pitch'][i]
        wrist = foot + V(0, 6.0 * np.cos(np.radians(lift)), -5.0 - 2.0 * np.sin(np.radians(lift)))
        elbow, wrist = two_bone(sh, wrist, 17.5 * st['height'], 18.0 * st['height'], V(side * .25, .1, -1))
        S.ball('fur', TORSO, sh + (elbow - sh) * .12 + V(side * .4, 1, 0), (8.6 * k, 11.5 * k, 11 * k), blend=6, amp=.45)
        S.ball('fur', grp, sh + (elbow - sh) * .42 + V(side * .8, 0, 0), (7.6 * k, 9.5 * k, 8.4 * k), blend=3, amp=.45)
        S.cone('fur', grp, sh, elbow, 8.6 * k, 6.6 * k, blend=3, amp=.45)
        S.cone('fur', grp, elbow, elbow + (wrist - elbow) * .45, 6.8 * k, 7.2 * k, blend=2.5, amp=.45)
        S.cone('fur', grp, elbow + (wrist - elbow) * .45, wrist, 7.2 * k, 5.6 * k, blend=3, amp=.45)
        S.cone('fur', grp, wrist, foot + V(0, 1.5, -1), 5.6 * k, 4.8 * k, blend=2.5, amp=.35)  # slim legs must still meet the paw
        root = elbow + V(side * 2, 0, -3)
        S.cone('fur', grp, root, root + V(side * 1.5, -5, -5) * B['shag'], 3.4, .4, blend=1.5, amp=.3)
        joints = (sh, elbow, wrist)
    else:
        grp, paw_grp = HIND[i], HPAW[i]
        hip = st['pelvis'] + V(side * 10.5 * B['hips'], 1, -1)
        foot, lift = st['hind'][i] * m, st['hind_pitch'][i]
        hock = foot + V(0, 12.0 * np.cos(np.radians(lift)), -6.0 - 8.0 * np.sin(np.radians(lift)))
        knee, hock = two_bone(hip, hock, 16.5 * st['height'], 17.0 * st['height'], V(side * .3, 0, 1))
        S.ball('fur', grp, hip + (knee - hip) * .34, (8.2 * k * B['hips'], 11.5 * k, 10.5 * k), blend=3, amp=.45)
        S.cone('fur', grp, hip, knee, 9.6 * k, 6.6 * k, blend=3, amp=.45)
        S.cone('fur', grp, knee, hock, 6.6 * k, 4.4 * k, blend=2.5, amp=.45)
        S.cone('fur', grp, hock, foot + V(0, 1.5, -2), 4.6 * k, 4.8 * k, blend=2.5, amp=.45)
        joints = (hip, knee, hock)
    paw(S, paw_grp, foot, lift, p * (1 if front else .93), st['claws'][i] if front else 0.0, front)
    st.setdefault('limbs', {})[('f' if front else 'h', i)] = (*joints, foot)


def paw(S, grp, foot, lift, p, claws, front):
    R = rx(lift)
    at = lambda x, y, z: foot + R @ V(x * p, y * p, z * p)
    S.ball('fur', grp, at(0, 0, 0), (7.0 * p, 4.6 * p, 6.8 * p), blend=1.5, amp=.25, rot=R)
    for n, x in enumerate((-4.6, -1.6, 1.6, 4.6)):
        z = 5.6 if n in (1, 2) else 4.2
        S.ball(f'toe{n}', grp, at(x, -1.2, z), (2.2 * p, 3.0 * p, 3.3 * p), blend=.3, rot=R)
        if claws > .05:
            a, b, c = at(x, -.6, z + 2.4), at(x * 1.12, -1.4, z + 2.4 + 3.4 * claws), at(x * 1.18, -4.6 * claws - 1, z + 2.6 + 4.2 * claws)
            S.cone('claw', grp + 20, a, b, 1.25, .9)
            S.cone('claw', grp + 20, b, c, .9, .2)


def tail_points(st, n=13):
    """A spline from the rump through the stance's tail controls, swayed by phase."""
    root = st['pelvis'] + V(0, 5, -12)
    ctl = [root] + [root + p for p in st['tail']]
    pts = []
    P = [2 * ctl[0] - ctl[1]] + ctl + [2 * ctl[-1] - ctl[-2]]
    segs = len(ctl) - 1
    for u in np.linspace(0, segs, n):
        k = min(int(u), segs - 1)
        t = u - k
        a, b, c, d = P[k:k + 4]
        pts.append(.5 * (2 * b + (c - a) * t + (2 * a - 5 * b + 4 * c - d) * t * t + (3 * b - a - 3 * c + d) * t ** 3))
    for i, q in enumerate(pts):
        w = (i / (n - 1)) ** 1.3
        q += V(st['sway'] * w * 11 * np.sin(st['wag'] - 2.2 * i / n), 0, 0)
        q[1] = max(q[1], 3.5)
    return pts


def tail_cones(S, pts, radii, mat='fur', grp=TAIL, amp=.45):
    for a, b, r1, r2 in zip(pts, pts[1:], radii, radii[1:]):
        S.cone(mat, grp, a, b, r1, r2, blend=1.0, amp=amp)


def tail(S, st, B, style, thick=1.0):
    pts = tail_points(st)
    st['tail_line'] = pts
    n = len(pts)
    base = np.linspace(5.4, 3.5, n) * thick
    if style == 'bob':
        tail_cones(S, pts[:4], (6.2, 6.0, 5.2, 3.0))
        st['tail_line'] = pts[:4]
        return
    if style == 'bushy':
        base = base + np.sin(np.linspace(0, np.pi * .92, n)) * 4.6
    if style == 'twin':
        lines = []
        for k, side in enumerate((-1, 1)):
            line = [q + V(side * 15 * (i / (n - 1)) ** 1.2, 3 * k * (i / (n - 1)), 0) for i, q in enumerate(pts)]
            tail_cones(S, line, base * .86, grp=TAIL if k == 0 else TAIL2)
            lines.append(line)
        st['tail_line'] = lines[0]
        st['tail_extra'] = lines[1]
        return
    tail_cones(S, pts, base)
    tip, way = pts[-1], unit(pts[-1] - pts[-3])
    if style == 'tufted':
        side = unit(np.cross(way, V(1, 0, 0)))
        S.ball('mane', TUFT, tip + way * 2, (5.2, 5.8, 5.2), amp=.8)
        for a, b in ((0, 0), (1, 0), (-1, 0), (0, 1), (0, -1)):
            d = way * 11 + V(a * 4.5, 0, 0) + side * b * 4.5
            S.cone('mane', TUFT, tip + way, tip + d, 3.6, .3, blend=1.5, amp=.5)


# ------------------------------------------------------------------ head
class Head:
    def __init__(self, st, shape):
        self.scale = HEAD_SCALE * shape['head']
        self.muzzle, self.cheek, self.ear = shape['muzzle'], shape['cheek'], shape['ear']
        self.F = Frame(ry(st['yaw']) @ rz(st['roll']) @ rx(st['pitch']), st['head'])
        self.gape = st['gape']

    def at(self, p):
        return self.F.at(V(*p) * self.scale)

    def ball(self, S, mat, grp, c, r, blend=0., amp=0., rot=I):
        k = self.scale
        S.add(mat, grp, 0, self.at(c), V(*r) * k, V(*c) * k, self.F.R, self.F.R @ rot, blend=blend, amp=amp)

    def cone(self, S, mat, grp, a, b, r1, r2, blend=0., amp=0.):
        S.cone(mat, grp, self.at(a), self.at(b), r1 * self.scale, r2 * self.scale, blend=blend, amp=amp)

    def m(self, x, y, z):
        """A point on the muzzle: it reaches further out, wider and deeper, by species."""
        dz, w, d = self.muzzle
        return V(x * w, y * d if y < -2 else y, z + dz * min(1.0, max(0.0, (z - 6) / 7)))

    def jaw(self, p):
        """A point on the lower jaw, swung open about the hinge."""
        return HINGE + rx(self.gape) @ (V(*p) - HINGE)

    def chain(self, S, mat, grp, x, pts, radii, blend=0., amp=0.):
        for a, b, r1, r2 in zip(pts, pts[1:], radii, radii[1:]):
            self.cone(S, mat, grp, (x * a[0], a[1], a[2]), (x * b[0], b[1], b[2]), r1, r2, blend=blend, amp=amp)


def skull(S, h):
    b = h.ball
    dz, mw, md = h.muzzle
    c = h.cheek
    b(S, 'fur', HEAD, (0, 2.0, -2.0), (11.6, 10.4, 10.4), amp=.3)
    for x in (-1, 1):
        b(S, 'fur', HEAD, (x * 6.6 * c, -2.8, 1.2), (7.2 * c, 6.8 * c, 6.8), blend=4, amp=.3)            # cheeks
        h.cone(S, 'fur', HEAD, (x * 10.0, 4.6, 6.0), (x * 3.0, 4.8, 10.6), 2.2, 2.5, blend=1.6)          # heavy brow
        b(S, 'eye', EYES, (x * EYE_AT[0], EYE_AT[1], EYE_AT[2]), tuple(EYE_R))
    h.cone(S, 'fur', HEAD, (0, 3.4, 8.0), h.m(0, -1.0, 13.6), 3.7, 3.5 * mw, blend=3)                     # nose bridge
    for x in (-1, 1):
        b(S, 'muzzle', FACE, h.m(x * 3.4, -5.0, 11.6), (4.8 * mw, 3.9 * md, 4.6), blend=1.4)             # whisker pads
    b(S, 'muzzle', FACE, h.m(0, -3.6, 11.0), (4.0 * mw, 3.4, 4.6), blend=1.4)
    h.cone(S, 'nose', FACE + EXTRA, h.m(-2.0, -1.5, 15.3), h.m(2.0, -1.5, 15.3), 1.5, 1.5, blend=.4)
    h.cone(S, 'nose', FACE + EXTRA, h.m(0, -1.8, 15.4), h.m(0, -3.2, 15.2), 1.5, .8, blend=.6)
    # lower jaw, hinged
    g = h.gape
    for x in (-1, 1):
        h.cone(S, 'jaw', JAW, h.jaw((x * 6.2, -6.5, 0)), h.jaw(h.m(x * 2.4, -8.4, 9.0)), 3.2, 2.6, blend=2)
    b(S, 'jaw', JAW, h.jaw(h.m(0, -8.6, 9.0)), (4.4 * mw, 2.7 * md, 4.6), blend=2, rot=rx(g))
    if g > 6:
        b(S, 'mouth', JAW + 2, (0, -6.2 - g * .05, 4.6 + dz * .4), (5.4, 2.6 + g * .09, 6.4 + dz * .4), blend=.5)
        b(S, 'tongue', JAW + 1, h.jaw((0, -6.6, 8.6 + dz * .6)), (2.9, 1.3, 5.0), rot=rx(g))
        for x in (-1, 1):
            h.cone(S, 'ivory', JAW + 3, h.jaw(h.m(x * 3.2, -6.8, 11.4)), h.jaw(h.m(x * 3.0, -3.0, 12.0)), 1.25, .2)
            h.cone(S, 'ivory', JAW + 3, h.m(x * 3.6, -6.4, 13.0), h.m(x * 3.5, -11.0, 13.4), 1.7, .25)
        for x in (-1.6, 0, 1.6):
            h.cone(S, 'ivory', JAW + 3, h.m(x, -7.0, 14.2), h.m(x, -9.0, 14.3), .8, .25)


# head shapes add to the skull
def head_bengal(S, h):
    for x in (-1, 1):
        for y, z, ex, ey, r in ((-3, 0, 17.5, -6, 3.6), (-6.5, 1, 15, -12, 3.2), (0, -3, 16, -1, 3.0)):
            h.cone(S, 'ruff', HEAD, (x * 9, y, z), (x * ex, ey, z - 3), r, .3, blend=1.4, amp=.3)


def head_siberian(S, h):
    for x in (-1, 1):
        for y, z, ex, ey, r in ((2, -5, 18, 3, 3.8), (-2, -2, 21, -5, 4.6), (-5.5, 0, 19.5, -12, 4.4), (-8, 0, 13.5, -16, 3.8), (-9.5, -3, 6, -18, 3.4)):
            h.cone(S, 'ruff', HEAD, (x * 8, y, z), (x * ex, ey, z - 4), r, .3, blend=2.2, amp=.35)


def head_sumatran(S, h):
    for x in (-1, 1):
        h.chain(S, 'ruff', HEAD, x, ((9, -5, 3), (14, -11, 4), (13, -20, 2)), (3.8, 2.6, .25), blend=1.2, amp=.3)
        h.chain(S, 'ruff', HEAD, x, ((10, -2, 0), (17, -7, -2), (20, -15, -5)), (3.6, 2.4, .25), blend=1.2, amp=.3)
    h.chain(S, 'ruff', JAW, 1, (tuple(h.jaw((0, -10, 9))), tuple(h.jaw((0, -16, 8)))), (2.8, .25), blend=1, amp=.3)


def head_broad(S, h):
    """A temple-guardian head: wide jowls and a knotted brow."""
    head_bengal(S, h)
    for x in (-1, 1):
        h.ball(S, 'fur', HEAD, (x * 9.6, -4.6, 2.0), (6.4, 6.0, 6.0), blend=3, amp=.3)
        for dx, dy, r in ((3.2, 7.4, 2.6), (7.0, 7.2, 2.2), (9.8, 5.6, 1.9)):
            h.ball(S, 'fur', HEAD, (x * dx, dy, 8.4 - dx * .25), (r, r, r), blend=.8)


def head_smooth(S, h):
    pass


RUFFS = {'smooth': head_smooth, 'bengal': head_bengal, 'siberian': head_siberian, 'sumatran': head_sumatran, 'guardian': head_broad}


def ear_shape(S, h, w, tall, tuft=False, notch=False):
    for x in (-1, 1):
        w *= h.ear
        tall_ = tall - (1 - h.ear) * 6
        base, top = (x * 7.6, 8.4, -2.0), (x * (9.4 + tall_ * .12), 12.2 + tall_, -2.4)
        h.cone(S, 'ear', EAR, base, top, w, w * .62, blend=1.0, amp=.2)
        h.cone(S, 'ear_in', EAR_IN, (x * 8.3, 10.2, .6 + w * .25), (x * (9.3 + tall * .1), 11.9 + tall * .8, .2), w * .40, w * .20, blend=.3)
        if tuft:
            h.cone(S, 'ruff', EAR, top, (x * (12 + tall * .2), 20 + tall * 1.5, -3), 2.0, .2, blend=1, amp=.3)
        if notch and x > 0:
            h.cone(S, 'scarcut', EAR_IN + 1, (x * 12.0, 15.5, .5), (x * 14.0, 19.0, -1), 1.6, 1.2)


EARS = {'round': lambda S, h: ear_shape(S, h, 4.7, 1.2), 'tall': lambda S, h: ear_shape(S, h, 4.2, 4.6),
        'tufted': lambda S, h: ear_shape(S, h, 4.2, 3.0, tuft=True), 'small': lambda S, h: ear_shape(S, h, 3.4, -.6),
        'torn': lambda S, h: ear_shape(S, h, 4.7, 1.2, notch=True)}


def fangs_saber(S, h):
    for x in (-1, 1):
        h.chain(S, 'ivory', TOOTH, x, tuple(h.m(*p) for p in ((4.6, -6.0, 12.6), (5.2, -11.5, 13.8), (4.6, -18.0, 12.4))), (2.1, 1.55, .25))


def fangs_tusks(S, h):
    for x in (-1, 1):
        h.chain(S, 'ivory', TOOTH + 1, x, (tuple(h.jaw((4.4, -8.2, 10.6))), tuple(h.jaw((8.0, -6.0, 12.6))), tuple(h.jaw((9.2, -.8, 11.4)))), (1.9, 1.3, .25))


def fangs_bared(S, h):
    for x in (-1, 1):
        h.chain(S, 'ivory', TOOTH, x, tuple(h.m(*p) for p in ((3.6, -7.0, 13.0), (3.6, -11.4, 13.6))), (1.45, .25))


FANGS = {'none': None, 'bared': fangs_bared, 'saber': fangs_saber, 'tusks': fangs_tusks}


# manes: (S, head, stance). The mass sits behind the face and runs down the chest and over the shoulders.
def locks(S, h, ring, z, reach, r, sweep, grp, mat='mane', skip_top=False, down=1.0):
    """A collar of pointed locks round the face."""
    for n, ang in enumerate(np.linspace(0, 2 * np.pi, ring + 1)[:-1]):
        x, y = np.sin(ang), np.cos(ang)
        if skip_top and y > .8:
            continue
        k = 1 + .16 * (n % 2)
        hang = down if y < 0 else 1.0
        h.cone(S, mat, grp + n % 2, (x * reach * .55, y * reach * .5 - 1, z), (x * reach * k, y * reach * .92 * k * hang - 2, z - sweep), r, .4, blend=1.6, amp=.6)


def mane_mass(S, h, st, size=1.0, chest=1.0):
    """The bulk of the mane: a great ruff round the head, falling to the chest and over the withers."""
    k = size
    h.ball(S, 'mane', MANE, (0, 1, -9), (19 * k, 20 * k, 10 * k), blend=5, amp=1.3)
    for x in (-1, 1):
        h.ball(S, 'mane', MANE, (x * 11 * k, -6, -7), (10 * k, 13 * k, 9 * k), blend=5, amp=1.3)
    h.ball(S, 'mane', MANE, (0, -13 * k, -5), (13 * k, 13 * k * chest, 9), blend=6, amp=1.3)
    c, n, w = st['chest'], st['neck'], st['hump']
    S.ball('mane', MANE, n + (c - n) * .45 + V(0, 0, 1), (19 * k, 21 * k, 15 * k), blend=8, amp=1.3)
    S.ball('mane', MANE, c + V(0, -8 * chest, 9), (15 * k, 18 * k * chest, 11), blend=8, amp=1.3)
    S.ball('mane', MANE, w + (n - w) * .5 + V(0, 3, 0), (11 * k, 11 * k, 14 * k), blend=8, amp=1.3)


def mane_lion(S, h, st):
    mane_mass(S, h, st)
    locks(S, h, 17, -6, 22.5, 6.2, 5, MANE + 2, skip_top=True, down=1.2)
    locks(S, h, 15, -12, 23, 7.0, 10, MANE + 4, down=1.15)
    for x, ln in ((-12, 13), (-4, 20), (4, 20), (12, 13)):
        root = st['chest'] + V(x * .8, -17, 13)
        S.cone('mane', MANE, root, root + V(x * .4, -ln, -1), 6.4, .4, blend=3, amp=.8)
    h.cone(S, 'mane', MANE + 1, (0, 11, -3), (0, 23, -11), 6.0, .5, blend=2, amp=.8)                  # forelock
    for x in (-1, 1):
        h.cone(S, 'mane', MANE + 1, (x * 4, 10, -3), (x * 11, 21, -10), 5.0, .5, blend=2, amp=.8)


def mane_king(S, h, st):
    """The oldest lions: a mane that swallows the shoulders and hangs under the belly."""
    mane_mass(S, h, st, 1.12, 1.18)
    locks(S, h, 19, -6, 28, 6.2, 4, MANE + 2, skip_top=True, down=1.3)
    locks(S, h, 17, -13, 28, 7.0, 10, MANE + 4, down=1.2)
    for t, ln in ((0, 20), (.35, 15), (.65, 11)):
        p = st['chest'] + (st['belly'] - st['chest']) * t
        for x in (-7, 7):
            root = p + V(x, -14, 4)
            S.cone('mane', MANE, root, root + V(x * .2, -ln, -4), 6.0, .4, blend=3, amp=.8)
    for x in (-1, 1):
        S.ball('mane', MANE, st['hump'] + V(x * 9, -4, 1), (11, 12, 13), blend=6, amp=1.3)


def mane_flowing(S, h, st):
    """A wind-blown mane streaming back over the spine."""
    mane_mass(S, h, st, .8, .75)
    locks(S, h, 13, -6, 21, 4.8, 6, MANE + 2, skip_top=True)
    back = st['hump']
    for n, (x, y, ln) in enumerate(((0, 14, 40), (-7, 10, 36), (7, 10, 36), (-12, 2, 30), (12, 2, 30), (-12, -8, 24), (12, -8, 24), (0, 6, 46))):
        a = h.at((x * .8, y * .9, -5))
        w = np.sin(st['wag'] + n * 1.3)
        mid = a + V(x * .5, 3 + w * 1.5, -ln * .45)
        S.cone('mane', MANE + n % 3, a, mid, 5.0, 3.6, blend=2, amp=.5)
        S.cone('mane', MANE + n % 3, mid, mid + V(x * .25, -3 - w * 3, -ln * .5), 3.6, .3, blend=1.5, amp=.5)


def mane_curls(S, h, st):
    """A temple guardian lion: rows of tight round curls."""
    mane_mass(S, h, st, .9, .85)
    for row, (z, rad, n, r) in enumerate(((-1, 17, 15, 4.0), (-6, 23, 18, 4.8), (-14, 21, 16, 4.8))):
        for k, ang in enumerate(np.linspace(0, 2 * np.pi, n + 1)[:-1] + row * .2):
            h.ball(S, 'mane', MANE + 1 + (k + row) % 4, (np.sin(ang) * rad, np.cos(ang) * rad * .95 - 2, z), (r, r, r), blend=.5)


def mane_crest(S, h, st):
    for n, (z, y) in enumerate(((5, 17), (1, 22), (-4, 23), (-9, 20), (-13, 16))):
        h.cone(S, 'mane', MANE + n % 2, (0, 8, z), (0, y, z - 6), 3.6, .3, blend=1, amp=.4)
    for n, t in enumerate((.1, .35, .6, .85)):
        root = st['neck'] + (st['hump'] - st['neck']) * t + V(0, 9, 0)
        S.cone('mane', MANE + n % 2, root, root + V(0, 9 - n, -7), 3.4, .3, blend=1, amp=.4)


def mane_beard(S, h, st):
    """A sage's beard and long brows."""
    for x, ln, r in ((0, 27, 4.2), (-4, 21, 3.4), (4, 21, 3.4)):
        h.chain(S, 'mane', MANE + 3, 1, (tuple(h.jaw((x * .7, -9, 9))), tuple(h.jaw((x, -9 - ln * .55, 12))), tuple(h.jaw((x * 1.5, -9 - ln, 9)))), (r, r * .7, .25), blend=1.2, amp=.5)
    for x in (-1, 1):
        h.chain(S, 'mane', MANE + 4, x, ((3.4, 6.2, 11.4), (10, 8.4, 10.6), (16, 5.0, 8), (18.5, -5, 6)), (2.0, 2.1, 1.4, .2), amp=.3)
        h.chain(S, 'mane', MANE + 5, x, (tuple(h.m(4.6, -5.2, 15.0)), (10, -8.5, 15), (12, -18, 11)), (1.6, 1.1, .2), amp=.3)


MANES = {'none': None, 'lion': mane_lion, 'king': mane_king, 'flowing': mane_flowing, 'curls': mane_curls, 'crest': mane_crest, 'sage': mane_beard}


def horn_jade(S, h):
    h.chain(S, 'horn', HORN, 1, ((0, 9, 6), (0, 17, 8), (0, 24, 6), (0, 29, 1)), (3.0, 2.3, 1.4, .2))


def horn_ox(S, h):
    for x in (-1, 1):
        h.chain(S, 'horn', HORN + (x > 0), x, ((8, 8, -1), (17, 11, -1), (21, 19, 2), (17, 27, 5)), (3.6, 2.9, 1.8, .2))


def horn_antlers(S, h):
    for x in (-1, 1):
        g = HORN + 2 + (x > 0)
        h.chain(S, 'horn', g, x, ((6, 9, -2), (12, 19, -5), (18, 27, -6), (17, 36, -5)), (2.4, 1.9, 1.3, .2))
        h.chain(S, 'horn', g, x, ((12, 19, -5), (11, 27, -1)), (1.5, .2))
        h.chain(S, 'horn', g, x, ((18, 27, -6), (26, 31, -7)), (1.3, .2))


def horn_demon(S, h):
    for x in (-1, 1):
        h.chain(S, 'horn', HORN + 4 + (x > 0), x, ((5, 9.5, 3), (9, 17, 3), (9, 23, -3), (6, 27, -10)), (3.0, 2.2, 1.4, .2))


HORNS = {'none': None, 'jade_horn': horn_jade, 'ox': horn_ox, 'antlers': horn_antlers, 'demon': horn_demon}


def brow_jewel(S, h):
    h.ball(S, 'trim', BROW, (0, 6.8, 9.2), (3.0, 3.6, 1.8))
    h.ball(S, 'jewel', BROW + 1, (0, 6.8, 10.4), (1.9, 2.5, 1.5))


def brow_third_eye(S, h):
    h.ball(S, 'trim', BROW, (0, 6.6, 9.0), (2.2, 3.8, 1.8))
    h.ball(S, 'third_eye', BROW + 1, (0, 6.6, 10.0), (1.3, 2.8, 1.5))


def brow_talisman(S, h):
    """A yellow paper talisman pasted to the forehead, the way hopping vampires wear them."""
    for x in (-1.2, 0, 1.2):
        h.chain(S, 'paper', BROW + 2, 1, ((x, 10.2, 9.6), (x, 5.0, 13.6), (x, .4, 16.6)), (1.2, 1.2, 1.2), blend=.5)


def brow_circlet(S, h):
    pts = ((-11, 5.0, 1), (-8, 7.6, 7), (0, 8.2, 10.0), (8, 7.6, 7), (11, 5.0, 1))
    for a, b in zip(pts, pts[1:]):
        h.cone(S, 'trim', BROW + 3, a, b, 1.3, 1.3)
    for x in (-5, 0, 5):
        h.cone(S, 'trim', BROW + 3, (x, 8.4, 9.4), (x * 1.25, 14.5 - abs(x) * .4, 7.4), 1.6, .3)


BROWS = {'none': None, 'jewel': brow_jewel, 'third_eye': brow_third_eye, 'talisman': brow_talisman, 'circlet': brow_circlet}


# ------------------------------------------------------------------ worn and grown things
def on_back(st, B, t, a, sink=2.0):
    """A point on the back and the way out of it: t runs rump (0) to withers (1), a rolls round the spine."""
    pel, belly, hump = st['pelvis'], st['belly'], st['hump']
    at = pel + (belly - pel) * (t / .5) if t < .5 else belly + (hump - belly) * ((t - .5) / .5)
    r = np.interp(t, (0, .5, 1), (13.5 * B['hips'], 12.8 * B['belly'], 14.5 * B['chest']))
    d = V(np.sin(a), np.cos(a), 0)
    return at + d * (r - sink), d


def ring(S, mat, grp, c, rx_, ry_, r, tilt=0.0, n=17):
    R = rx(tilt)
    pts = [c + R @ V(np.sin(a) * rx_, np.cos(a) * ry_, 0) for a in np.linspace(0, 2 * np.pi, n)]
    for a, b in zip(pts, pts[1:]):
        S.cone(mat, grp, a, b, r, r)
    return pts


def neck_at(st, B):
    a, b = st['neck'], st['head'] + V(0, -2, -5)
    c = a + (b - a) * .15
    d = unit(b - a)
    return c, float(np.degrees(np.arctan2(-d[1], d[2])))


def collar_bell(S, st, B):
    c, tilt = neck_at(st, B)
    pts = ring(S, 'cloth', EXTRA + 1, c, 13.0, 13.0, 2.2, tilt)
    low = pts[8] + V(0, -4, 3.0)
    S.ball('trim', EXTRA + 2, low, (5.0, 5.2, 4.6))
    S.cone('trim', EXTRA + 2, low + V(0, -3.2, 0), low + V(0, -4.4, 0), 5.6, 5.6)
    S.ball('dark', EXTRA + 3, low + V(0, -1, 4.4), (1.2, 2.2, 1.0))


def collar_beads(S, st, B):
    c, tilt = neck_at(st, B)
    R = rx(tilt)
    for i, a in enumerate(np.linspace(0, 2 * np.pi, 19)[:-1]):
        drop = V(0, -5 * max(0, -np.cos(a)), 3 * max(0, -np.cos(a)))
        S.ball('wood', EXTRA + 1 + i % 2, c + R @ V(np.sin(a) * 13.4, np.cos(a) * 13.4, 0) + drop, (3.0, 3.0, 3.0))
    low = c + R @ V(0, -14, 0) + V(0, -8, 5)
    S.ball('jewel', EXTRA + 4, low, (4.2, 4.4, 4.0))
    S.cone('cloth', EXTRA + 5, low + V(0, -3.5, 0), low + V(0, -11, 0), 1.2, 3.0)


def collar_scarf(S, st, B):
    c, tilt = neck_at(st, B)
    pts = ring(S, 'cloth', EXTRA + 1, c, 12.8, 12.8, 3.6, tilt)
    k = pts[5]
    wave = np.sin(st['wag'])
    for n, (dx, dy) in enumerate(((0, 0), (3, -3))):
        a = k + V(6 + dx, -1 + dy, -8)
        b = a + V(9 + dx, 1 + 3 * wave * (-1) ** n, -14)
        for p, q, r1, r2 in ((k, a, 3.0, 2.8), (a, b, 2.8, 2.6), (b, b + V(6, -2 - 3 * wave, -12), 2.6, .8)):
            S.cone('cloth', EXTRA + 2 + n, p, q, r1, r2)


def collar_torque(S, st, B):
    c, tilt = neck_at(st, B)
    pts = ring(S, 'trim', EXTRA + 1, c, 13.2, 13.2, 2.6, tilt)
    S.ball('jewel', EXTRA + 2, pts[8] + V(0, -1, 2.4), (3.6, 4.0, 2.6))


NECKS = {'none': None, 'bell': collar_bell, 'beads': collar_beads, 'scarf': collar_scarf, 'torque': collar_torque}


def saddle_cloth(S, st, B, mat='cloth'):
    """A war blanket draped over the back, with a gold hem and tassels."""
    for k, t in enumerate(np.linspace(.3, .82, 6)):
        for a0, a1 in zip(np.linspace(-1.75, 1.75, 11), np.linspace(-1.75, 1.75, 11)[1:]):
            p, _ = on_back(st, B, t, a0, sink=-.6)
            q, _ = on_back(st, B, t, a1, sink=-.6)
            S.cone(mat, EXTRA + 6, p, q, 3.0, 3.0, blend=2)
    for a in (-1.75, 1.75):
        row = [on_back(st, B, t, a, sink=-1.6)[0] for t in np.linspace(.28, .84, 7)]
        for p, q in zip(row, row[1:]):
            S.cone('trim', EXTRA + 7, p, q, 2.0, 2.0)
        for p in row[::2]:
            S.cone('trim', EXTRA + 8, p, p + V(0, -3, 0), .9, .9)
            S.cone('tassel', EXTRA + 9, p + V(0, -3, 0), p + V(0, -9, 0), 1.4, 2.6)
    for t in (.28, .84):
        row = [on_back(st, B, t, a, sink=-1.6)[0] for a in np.linspace(-1.75, 1.75, 13)]
        for p, q in zip(row, row[1:]):
            S.cone('trim', EXTRA + 7, p, q, 1.8, 1.8)


def back_saddle(S, st, B):
    saddle_cloth(S, st, B)


def back_scroll(S, st, B):
    """A sect's scripture rack: a saddle carrying great rolled sutras."""
    saddle_cloth(S, st, B)
    for n, (t, y) in enumerate(((.48, 8.5), (.66, 8.5), (.57, 17))):
        p, _ = on_back(st, B, t, 0, sink=0)
        c = p + V(0, y - 3, 0)
        S.cone('paper', EXTRA + 10 + n, c + V(-12, 0, 0), c + V(12, 0, 0), 5.2, 5.2)
        for x in (-13.5, 13.5):
            S.cone('wood', EXTRA + 13 + n, c + V(x * .9, 0, 0), c + V(x * 1.2, 0, 0), 3.4, 3.4)
        S.cone('cloth', EXTRA + 16 + n, c + V(-1.5, 0, 0), c + V(1.5, 0, 0), 5.9, 5.9)


def back_banners(S, st, B):
    saddle_cloth(S, st, B)
    frame, _ = on_back(st, B, .62, 0, sink=-2)
    S.ball('wood', EXTRA + 10, frame, (8, 5, 6))
    for n, (lean, ln) in enumerate(((-.9, 38), (0, 48), (.9, 38))):
        way = unit(V(lean * .65, 1, -.35))
        top = frame + way * ln
        S.cone('wood', EXTRA + 20 + n, frame, top, 1.5, 1.3)
        S.ball('trim', EXTRA + 24 + n, top + way * 2.5, (2.4, 3.6, 2.4))
        out = unit(V(.35 if lean >= 0 else -.35, -.1, -1))
        for k in range(8):
            at = top - way * (2 + k * 3.4)
            wave = V(2.2 * np.sin(st['wag'] + k * .9 + n), 0, 0)
            S.cone('banner', EXTRA + 28 + n, at, at + out * (24 - k * 2.2) + wave, 2.6, 1.8, blend=2)


def back_spikes(S, st, B, mat='crystal'):
    for n, (t, a, ln, r) in enumerate(((.95, 0, 24, 5.4), (.76, 0, 30, 6.0), (.57, 0, 24, 5.4), (.39, 0, 19, 4.6), (.21, 0, 14, 3.8),
                                        (.86, -.65, 18, 4.6), (.86, .65, 18, 4.6), (.62, -.7, 15, 4.0), (.62, .7, 15, 4.0))):
        root, d = on_back(st, B, t, a, sink=3.5)
        way = unit(d + V(0, .25, -.55))
        mid = root + way * ln * .55
        S.cone(mat, EXTRA + 40 + n, root, mid, r * .7, r)
        S.cone(mat, EXTRA + 40 + n, mid, root + way * ln, r, .25)


def back_flames(S, st, B):
    """Fire running the length of the spine, licking up and back."""
    for n, (t, a, ln, r) in enumerate(((1.08, 0, 34, 7.5), (1.0, -.7, 26, 6.0), (1.0, .7, 26, 6.0), (.8, 0, 38, 8.0), (.64, -.55, 24, 6.0),
                                        (.64, .55, 24, 6.0), (.48, 0, 30, 7.0), (.26, -.4, 20, 5.0), (.26, .4, 20, 5.0), (.08, 0, 22, 5.5))):
        root, d = on_back(st, B, t, a, sink=3)
        beat = st['wag'] + n * 2.1
        ln *= 1 + .16 * np.sin(beat)
        way = unit(d * .5 + V(0, 1, -.65))
        p1 = root + way * ln * .5 + V(np.sin(beat + 1.3) * 2.0, 0, 0)
        tip = p1 + unit(way + V(0, .7, 0)) * ln * .5 + V(np.sin(beat + 2.6) * 3.4, 0, 0)
        S.cone('flame', EXTRA + 50, root, p1, r, r * .6, blend=3.5)
        S.cone('flame', EXTRA + 50, p1, tip, r * .6, .2, blend=2.5)


def back_swords(S, st, B):
    """The swords of everyone who tried."""
    for n, (t, a, lean) in enumerate(((.92, -.35, -.5), (.72, .3, .35), (.5, -.15, -.1), (.34, .55, .6), (.8, -.8, -.9))):
        root, d = on_back(st, B, t, a, sink=2)
        way = unit(V(lean * .55, 1, -.45))
        side = unit(np.cross(way, V(0, 0, 1)))
        guard = root + way * 17
        S.cone('blade', EXTRA + 60 + n, root, guard, .9, 2.2)
        S.cone('trim', EXTRA + 66 + n, guard - side * 5, guard + side * 5, 1.4, 1.4)
        S.cone('wrap', EXTRA + 72 + n, guard, guard + way * 8, 1.5, 1.5)
        S.ball('trim', EXTRA + 66 + n, guard + way * 9, (2.0, 2.0, 2.0))
        S.cone('tassel', EXTRA + 78 + n, guard + way * 9, guard + way * 6 + V(6 * np.sign(lean), -8, -3), .9, 2.0)


BACKS = {'none': None, 'saddle': back_saddle, 'sutras': back_scroll, 'banners': back_banners, 'crystals': back_spikes,
         'flames': back_flames, 'swords': back_swords}


def band(S, mat, grp, p, way, r, thick):
    """A flat ring round a limb."""
    u = unit(np.cross(way, V(0, 0, 1) if abs(way[2]) < .9 else V(1, 0, 0)))
    v = np.cross(way, u)
    pts = [p + (u * np.cos(a) + v * np.sin(a)) * r for a in np.linspace(0, 2 * np.pi, 13)]
    for a, b in zip(pts, pts[1:]):
        S.cone(mat, grp, a, b, thick, thick)


def bracers(S, st, B):
    """Forged vambraces: a plate sleeve down the forearm with a rim at each end."""
    for i in (0, 1):
        _, elbow, wrist, _ = st['limbs'][('f', i)]
        k = B['limb']
        way = unit(wrist - elbow)
        a, b = elbow + (wrist - elbow) * .48, elbow + (wrist - elbow) * .92
        S.cone('iron', EXTRA + 84 + i, a, b, 7.6 * k, 6.4 * k)
        band(S, 'trim', EXTRA + 86 + i, a, way, 7.5 * k, 1.6)
        band(S, 'trim', EXTRA + 86 + i, b, way, 6.4 * k, 1.5)
        S.ball('jewel', EXTRA + 88 + i, (a + b) / 2 + V(0, 0, 7.0 * k), (2.2, 2.8, 1.6))


def wraps(S, st, B):
    for key, (j0, j1, j2, foot) in list(st['limbs'].items()):
        k = B['limb']
        a, b = (j1 + (j2 - j1) * .55, j2) if key[0] == 'f' else (j2, j2 + (foot - j2) * .5)
        r = (6.9 if key[0] == 'f' else 5.3) * k
        step = unit(b - a) * np.linalg.norm(b - a) / 3
        for n in range(3):
            S.cone('wrap', (EXTRA + 90 + (n % 2)) + 2 * (key[1] + 2 * (key[0] == 'h')), a + step * n, a + step * (n + .85), r, r)


def shackles(S, st, B):
    for key, (j0, j1, j2, foot) in list(st['limbs'].items()):
        a = j2 + (j1 - j2) * .16
        d = unit(j1 - j2)
        r = (7.2 if key[0] == 'f' else 5.6) * B['limb']
        S.cone('iron', EXTRA + 100 + key[1] + 2 * (key[0] == 'h'), a - d * 2, a + d * 2, r, r)
        if key[0] == 'f':
            p = a + V(0, -r, -1)
            for n in range(4):                       # a broken chain
                q = p + V((-1 if key[1] == 0 else 1) * 1.8, -2.2, -2.8)
                if q[1] < 2:
                    break
                S.ball('iron', EXTRA + 104 + (n % 2), (p + q) / 2, (1.8, 2.2, 1.8))
                p = q


GUARDS = {'none': None, 'bracers': bracers, 'wraps': wraps, 'shackles': shackles}


def aura_cloud(S, st, B):
    """The cloud under the feet."""
    for i, key in enumerate((('f', 0), ('f', 1), ('h', 0), ('h', 1))):
        foot = st['limbs'][key][3]
        for n, (dx, dy, dz, r) in enumerate(((0, -1, 0, 8.5), (-7, -2, -3, 6), (7, -2, -2, 6), (0, -2, -9, 6.5), (2, -2.5, 7, 5.5))):
            q = foot + V(dx + 1.2 * np.sin(st['wag'] + n), dy, dz)
            q[1] = max(q[1], r * .55)
            S.ball('cloud', EXTRA + 110 + i, q, (r, r * .66, r), blend=2.5)


def aura_orbs(S, st, B):
    c = st['chest']
    for n, (x, y, z, r) in enumerate(((-40, 26, 6, 4.6), (40, 32, -6, 4.0), (-28, 44, -26, 3.2), (36, 4, 24, 3.4), (16, 46, -36, 2.8))):
        q = c + V(x, y + 4 * np.sin(st['wag'] + n * 1.4), z)
        S.ball('orb', EXTRA + 116 + n, q, (r, r, r))
        S.cone('orb', EXTRA + 116 + n, q, q + V(2 * np.sin(st['wag'] * 2 + n), r * 2.8, -2), r * .8, .2, blend=2)


def aura_pearl(S, st, B):
    """A flaming pearl circling the shoulders."""
    a = st['wag']
    q = st['chest'] + V(34 * np.cos(a), 22 + 3 * np.sin(2 * a), 26 * np.sin(a))
    S.ball('orb', EXTRA + 122, q, (6, 6, 6))
    for n, (dx, dy, ln) in enumerate(((0, 1, 15), (-.7, .8, 10), (.7, .8, 10))):
        d = unit(V(dx, dy, -.3))
        S.cone('flame', EXTRA + 123, q + d * 5, q + d * (5 + ln * (1 + .2 * np.sin(a * 3 + n))), 3.4, .2)


AURAS = {'none': None, 'cloud': aura_cloud, 'orbs': aura_orbs, 'pearl': aura_pearl}

TAILS = tuple(TAIL_SHAPES)
EYES_PLAIN = ('amber', 'gold', 'green', 'ice', 'copper', 'blind')
EYES_SPIRIT = ('ruby', 'sapphire', 'topaz', 'amethyst')

LAYERS = {
    'species': list(NATURE), 'body': list(FRAMES_OF), 'legs': list(LEGS), 'skull': list(SKULLS), 'build': list(BUILDS), 'ruff': list(RUFFS), 'ears': list(EARS), 'eyes': [*EYES_PLAIN, *EYES_SPIRIT], 'fangs': list(FANGS),
    'tail': list(TAILS), 'mane': list(MANES), 'horns': list(HORNS), 'brow': list(BROWS), 'neck': list(NECKS), 'back': list(BACKS),
    'guards': list(GUARDS), 'aura': list(AURAS), 'marks': ['none', 'king', 'scar', 'war_paint', 'ink_seal'],
}
SUPERNATURAL = {'eyes': set(EYES_SPIRIT), 'tail': {'twin'}, 'mane': {'sage', 'curls', 'flowing'}, 'horns': {'jade_horn', 'ox', 'antlers', 'demon'},
                'brow': {'third_eye', 'talisman', 'jewel', 'circlet'}, 'back': {'crystals', 'flames'}, 'aura': {'cloud', 'orbs', 'pearl'}, 'fangs': {'tusks', 'saber'}}


def build(spec, st):
    body, legs, skull_q = FRAMES_OF[spec['body']], LEGS[spec['legs']], SKULLS[spec['skull']]
    tail_len, tail_rad = TAIL_SHAPES[spec['tail']]
    st = shaped(st, body['length'], legs['height'], tail_len)
    B = dict(BUILDS[spec['build']])
    for k in ('chest', 'hips', 'belly'):
        B[k] *= body[k]
    for k in ('limb', 'paw'):
        B[k] *= legs[k]
    B['hump'] = body['hump']
    q = dict(skull_q, ear=.85 if spec['ears'] == 'small' else 1.0)
    S = Sculpt()
    torso(S, st, B)
    for i in (0, 1):
        leg(S, st, i, B, True)
        leg(S, st, i, B, False)
    tail(S, st, B, spec['tail'], tail_rad)
    h = Head(st, q)
    skull(S, h)
    RUFFS[spec['ruff']](S, h)
    EARS[spec['ears']](S, h)
    for table, key in ((FANGS, 'fangs'), (HORNS, 'horns'), (BROWS, 'brow')):
        if table[spec[key]]:
            table[spec[key]](S, h)
    if MANES[spec['mane']]:
        MANES[spec['mane']](S, h, st)
    for table, key in ((NECKS, 'neck'), (BACKS, 'back'), (GUARDS, 'guards'), (AURAS, 'aura')):
        if table[spec[key]]:
            table[spec[key]](S, st, B)
    return dict(prims=S.prims, owner=S.owner, head=h.F, head_scale=h.scale, muzzle=h.muzzle, stance=st)
