"""Crane anatomy. One function per part, hung on a small skeleton (a stance), so any layer combination
animates without extra work.

x = screen right from the front, y = up, z = forward, ground y = 0."""
import numpy as np
from ape.anatomy import Sculpt, unit
from tortoise.anatomy import rx, ry, rz

V = lambda *a: np.array(a, float)

# blend groups: parts in one group melt together, different groups keep a crisp edge
TORSO, NECK, HEAD, EYES, BEAK, CREST = 0, 1, 2, 11, 12, 70
NECK2, HEAD2, BEAK2 = 3, 6, 13
LEG, FOOT = (4, 5), (8, 9)
TAIL, GEAR, WING, VANE = 14, 100, (20, 40), (24, 44)          # feathers cycle through their own groups

# ------------------------------------------------------------------ frames
BUILDS = {   # body radii, neck thickness, leg thickness, feather width
    'sacred': dict(body=1.0, neck=1.0, leg=1.0, feather=1.0),
    'mountain': dict(body=1.2, neck=1.2, leg=1.3, feather=1.15),
    'reed': dict(body=.82, neck=.82, leg=.82, feather=.85),
    'war_crane': dict(body=1.12, neck=1.3, leg=1.45, feather=1.05),
    'elder': dict(body=1.14, neck=.95, leg=1.0, feather=1.2),
}
# each species is its own frame: body length and girth, leg and neck length, head size
FRAMES_OF = {
    'red_crowned': dict(body=1.0, length=1.0, legs=1.0, neck=1.0, head=1.0),
    'sarus': dict(body=1.05, length=1.05, legs=1.22, neck=1.14, head=1.04),
    'grey_crowned': dict(body=1.04, length=.94, legs=.94, neck=.86, head=1.1),
    'demoiselle': dict(body=.82, length=.9, legs=.8, neck=.76, head=.94),
    'black_necked': dict(body=1.12, length=1.0, legs=.86, neck=.9, head=1.0),
}


def two_bone(root, tip, l1, l2, pole):
    d = tip - root
    n = np.linalg.norm(d)
    axis = d / n
    n = min(max(n, abs(l1 - l2) + .1), l1 + l2 - .1)
    tip = root + axis * n
    along = (l1 * l1 - l2 * l2 + n * n) / (2 * n)
    side = pole - axis * (pole @ axis)
    return root + axis * along + unit(side) * np.sqrt(max(0.0, l1 * l1 - along * along)), tip


def bezier(p0, p1, p2, p3, n):
    t = np.linspace(0, 1, n)[:, None]
    u = 1 - t
    return u ** 3 * p0 + 3 * u * u * t * p1 + 3 * u * t * t * p2 + t ** 3 * p3


class Crane:
    """A Sculpt that also remembers each feather's quill, direction and length, for markings."""

    def __init__(self):
        self.S = Sculpt()
        self.info = {}
        self.turn = 0

    def ball(self, mat, grp, c, r, blend=0., rot=None):
        self.S.ball(mat, grp, c, r, blend=blend, **({} if rot is None else {'rot': rot}))

    def cone(self, mat, grp, a, b, r1, r2, blend=0.):
        self.S.cone(mat, grp, a, b, r1, r2, blend=blend)

    def feather(self, mat, grp, root, way, length, width, normal=(0, 1, 0), thick=1.15, blend=0.):
        """A flat leaf of an ellipsoid from its quill at `root`, lying in the plane whose normal is given."""
        z = unit(way)
        n = np.asarray(normal, float)
        y = n - z * (n @ z)
        y = unit(y) if np.linalg.norm(y) > .05 else unit(np.cross(z, V(1, 0, 0)))
        R = np.stack([np.cross(y, z), y, z], 1)
        self.info[len(self.S.prims)] = (np.asarray(root, float), z, float(length), float(width), R[:, 0])
        self.turn += 1
        self.ball(mat, grp, root + z * length / 2, (width / 2, thick, length / 2), blend=blend, rot=R)

    def leaf(self, mat, root, way, length, width, normal=(0, 1, 0), base=GEAR, thick=1.15):
        """A feather that keeps a crisp edge against its neighbours."""
        self.feather(mat, base + self.turn % 4, root, way, length, width, normal, thick)


# ------------------------------------------------------------------ body
def torso(C, st, B):
    pel, belly, chest = st['pelvis'], st['belly'], st['chest']
    k = B['body']
    C.ball('body', TORSO, belly, (12.5 * k, 13 * k, 19 * k * B['length']))
    C.ball('body', TORSO, chest, (11 * k, 12 * k, 12 * k), blend=8)
    C.ball('body', TORSO, pel, (9 * k, 9.5 * k, 13 * k), blend=8)
    C.cone('body', TORSO, chest + V(0, 2, 3), st['neck_line'][3], 9 * k, 4.6 * B['neck'], blend=5)
    # a row of breast and belly plumes so the body reads as feathered, not smooth
    for row, (y, z, ln) in enumerate(((-4, 7, 11), (-8, 1, 12), (-10, -8, 11))):
        for x in (-6, -2, 2, 6):
            root = chest + V(x * k, y * k, (z + (abs(x) < 4) * 2) * k)
            C.leaf('body', root, V(x * .03, -.75, -.55), ln * k, 5.2 * B['feather'], V(x * .1, -.2, 1), base=GEAR + 8, thick=1.4)


def neck(C, line, B, grp):
    k = B['neck']
    n = len(line)
    for i in range(n - 1):
        r = lambda j: (6.2 - 3.0 * min(1, j / (n * .55)) + .5 * max(0, j / (n - 1) - .8) * 5) * k
        C.cone('neck', grp, line[i], line[i + 1], r(i), r(i + 1), blend=1.2)


def head(C, H, B, spec, grp, eye_size):
    """H: head centre, frame R (columns right, up, forward), size."""
    c, R, k = H
    at = lambda x, y, z: c + R @ V(x, y, z) * k
    ball = lambda mat, g, p, r, blend=0.: C.ball(mat, g, at(*p), V(*r) * k, blend=blend, rot=R)
    cone = lambda mat, g, a, b, r1, r2, blend=0.: C.cone(mat, g, at(*a), at(*b), r1 * k, r2 * k, blend=blend)
    ball('head', grp, (0, 0, 0), (6.4, 6.4, 7.2))
    ball('head', grp, (0, -1.6, 3.6), (4.6, 4.2, 5.4), 3)
    ball('crown', grp, (0, 4.6, 1.4), (4.2, 2.6, 5.0), .6)
    for x in (-1, 1):
        ball('eye', EYES, (x * 4.7, .8, 3.8), V(2.35, 2.35, 2.35) * eye_size)
    gape = spec['gape']
    bg = BEAK if grp == HEAD else BEAK2
    for mat, pts in BEAKS[spec['beak']](gape):
        for (p0, r0), (p1, r1) in zip(pts, pts[1:]):
            cone(mat, bg, p0, p1, r0, r1, .4)
    if spec['beak'] == 'serrated':
        for x in (-1, 1):
            for z in (11, 15, 19, 23):
                cone('ivory', bg + 90, (x * 1.5, -2.6, z), (x * 2.0, -5.6, z + .6), .9, .1)
    return at, ball, cone


# the beak: upper and lower mandible as (point, radius) chains in head space
BEAKS = {
    'spear': lambda g: [('beak', [((0, -.6, 6), 3.0), ((0, -1.8, 16), 1.7), ((0, -3.0, 26), .35)]),
                        ('beak', [((0, -3.4, 6), 2.0), ((0, -3.6 - g * .12, 15), 1.1), ((0, -3.6 - g * .3, 23), .3)])],
    'needle': lambda g: [('beak', [((0, -.8, 6), 2.4), ((0, -3, 20), 1.1), ((0, -6.6, 34), .3)]),
                         ('beak', [((0, -3.2, 6), 1.5), ((0, -4.6 - g * .2, 19), .7), ((0, -7.6 - g * .4, 31), .2)])],
    'short': lambda g: [('beak', [((0, -.8, 6), 3.0), ((0, -1.9, 12), 1.7), ((0, -2.8, 17), .4)]),
                        ('beak', [((0, -3.6, 6), 2.0), ((0, -3.6 - g * .15, 14), .4)])],
    'hooked': lambda g: [('beak', [((0, -.4, 6), 3.4), ((0, -.6, 14), 2.6), ((0, -2.4, 19), 1.8), ((0, -6.6, 19.6), .4)]),
                         ('beak', [((0, -3.8, 6), 2.2), ((0, -4.4 - g * .18, 14), 1.0), ((0, -5.0 - g * .3, 16), .4)])],
    'heavy': lambda g: [('beak', [((0, -.6, 6), 4.0), ((0, -1.6, 15), 3.0), ((0, -3.4, 22), .8)]),
                        ('beak', [((0, -4.4, 6), 2.9), ((0, -4.8 - g * .18, 14), 2.0), ((0, -5.0 - g * .3, 19), .6)])],
    'serrated': lambda g: [('beak', [((0, -.6, 6), 3.0), ((0, -1.6, 18), 1.8), ((0, -3.4, 28), .35)]),
                           ('beak', [((0, -4.0, 6), 2.0), ((0, -5.2 - g * .2, 17), 1.1), ((0, -5.4 - g * .35, 25), .3)])],
}


def leg(C, st, i, B):
    """A crane's leg: the visible backward 'knee' is its ankle. Fixed bones, so feet go anywhere."""
    side = -1 if i == 0 else 1
    k = B['leg']
    hip = st['pelvis'] + V(side * 6.0 * B['body'], -3, 7)
    foot = st['feet'][i] * V(side, 1, 1)
    ankle, foot = two_bone(hip, foot + V(0, 2.2, 0), 25 * B['legs'], 29 * B['legs'], V(side * .1, 0, -1))
    foot = foot - V(0, 2.2, 0)
    g = LEG[i]
    C.ball('body', TORSO, hip + (ankle - hip) * .18, (4.8 * B['body'], 7 * B['body'], 5.8 * B['body']), blend=4)
    C.cone('body', TORSO, hip, hip + (ankle - hip) * .42, 4.6 * k, 2.4 * k, blend=2)
    C.cone('leg', g, hip + (ankle - hip) * .3, ankle, 2.1 * k, 1.9 * k)
    C.ball('leg', g, ankle, V(2.6, 2.8, 2.6) * k, blend=1)
    C.cone('leg', g, ankle, foot + V(0, 2.2, 0), 1.8 * k, 1.6 * k, blend=1)
    curl = st['curl'][i]
    root = foot + V(0, 2.2, 0)
    for n, (ax, az, ln) in enumerate(((-.62, .78, 12), (0, 1, 14.5), (.62, .78, 12), (0, -1, 7.5))):
        way = V(ax * side, 0, az)
        mid = root + way * ln * .55 * (1 - .4 * curl) + V(0, -.9 - curl * 4, 0)
        end = root + way * ln * (1 - .7 * curl) + V(0, -1.3 - curl * 8, 0)
        C.cone('leg', FOOT[i] + 20 * (n % 2), root, mid, 1.7 * k, 1.2 * k, blend=.4)
        C.cone('leg', FOOT[i] + 20 * (n % 2), mid, end, 1.2 * k, .9 * k, blend=.4)
        C.cone('claw', FOOT[i] + 40, end, end + way * 2.6 + V(0, -.9 - curl * 2, 0), .9, .1)
    st.setdefault('limbs', {})[i] = (hip, ankle, foot)


# ------------------------------------------------------------------ wings
# Joints for the +x wing relative to the chest, folded and fully spread, as (elbow, wrist, hand tip)
FOLD = (V(5.2, 1, -13), V(6.0, 3.5, 3), V(5.2, -5, -14))
SPREAD = (V(20, 8, -6), V(40, 16, 0), V(56, 18, -4))
WINGS = {   # primaries, their length, width, how far they fan; secondaries
    'broad': dict(n=9, long=34, wide=8.6, fan=1.0, sec=28, shape=(.7, .85, .95, 1, 1.05, 1.05, 1, .92, .8), sn=8),
    'long': dict(n=10, long=45, wide=7.2, fan=.8, sec=25, shape=(.6, .7, .8, .9, 1, 1.08, 1.14, 1.16, 1.1, .95), sn=9),
    'blade': dict(n=7, long=40, wide=6.0, fan=1.25, sec=30, shape=(.7, .9, 1.05, 1.2, 1.25, 1.2, 1.05), sn=7),
    'ragged': dict(n=9, long=36, wide=7.0, fan=1.1, sec=29, shape=(.8, .55, 1.05, .7, 1.15, .62, 1.1, .8, .75), sn=8),
    'cloud_sleeve': dict(n=8, long=30, wide=10.5, fan=.9, sec=42, shape=(1.0, 1.1, 1.2, 1.25, 1.15, 1.05, .9, .75), sn=8),
    'four': dict(n=8, long=33, wide=7.8, fan=1.0, sec=26, shape=(.7, .85, .95, 1, 1.05, 1, .9, .8), sn=7),
}


def wing(C, st, B, i, kind, open_, raise_, sweep, mat_flight='flight', scale=1.0, drop=0.0):
    side = -1 if i == 0 else 1
    m = V(side, 1, 1)
    W = WINGS[kind]
    k = B['body']
    shoulder = st['chest'] + V(side * 8.0 * k, 5.5 * k - drop, -1)
    spin = rz(side * raise_ * open_) @ ry(-side * sweep * open_)
    joints = [shoulder]
    for a, b in zip(FOLD, SPREAD):
        closed = a * V(k, k, B['length'])
        joints.append(shoulder + (closed + (spin @ ((b * scale) * m) * m - closed) * open_) * m)
    sh, el, wr, tip = joints
    base, vane = WING[i], VANE[i]
    up = unit((V(side, .25, 0) * (1 - open_)) + (spin @ V(0, .66, .75)) * open_)     # spread wings turn their face forward
    f = B['feather']
    shut = 1 - open_
    # the arm itself: a rounded leading edge under small coverts (a shut wing tucks it under the shield)
    if open_ >= .2:
        r = .5 + .5 * open_
        C.cone('covert', base, sh, el, 4.4 * k * r, 3.2 * k * r, blend=2)
        C.cone('covert', base, el, wr, 3.2 * k * r, 2.4 * k * r, blend=2)
        C.cone('covert', base, wr, tip, 2.4 * k * r, 1.0, blend=2)
    back_open, back_shut = V(side * .04, -.78, -.62), V(0, -.2, -1)
    trail = lambda shut_way, open_way: unit(shut_way * shut + (spin @ (open_way * m) * m) * open_)
    along = lambda t: sh + (el - sh) * min(1, t * 2) if t < .5 else el + (wr - el) * (t - .5) * 2
    # secondaries trail from the forearm and upper arm
    for n in range(W['sn']):
        t = n / max(1, W['sn'] - 1)
        way = trail(back_shut, back_open)
        ln = W['sec'] * scale * (.82 + .25 * np.sin(np.pi * (t * .8 + .1))) * (.82 + .18 * open_)
        root = along(t) + up * (.2 + .25 * (n % 2)) + V(0, -7 * shut * np.sin(np.pi * t), 0)
        C.feather(mat_flight, vane + n % 3, root, way, ln, W['wide'] * f * 1.05, up)
    # primaries fan from the hand, outermost longest
    for n in range(W['n']):
        t = n / (W['n'] - 1)
        root = wr + (tip - wr) * t * .9 + V(0, -3.5 * shut * (1 - t), 0)
        a = (t * 1.3 - .05) * W['fan']
        a = min(a, 1.5)
        spread_way = V(np.sin(a), -.72 * np.cos(a) + .1, -.66 * np.cos(a))
        ln = W['long'] * scale * W['shape'][n] * (.78 + .22 * open_)
        C.feather(mat_flight, vane + 3 + n % 3, root, trail(V(-side * .06 * t, -.22 + .05 * t, -1), spread_way), ln, W['wide'] * f, up)
    # three rows of coverts lie over the quills; folded, they stack down the flank like tiles
    folded = open_ < .3
    if folded:                                   # a shut wing is one smooth shield with a scalloped hem, not a stack of rolls
        mid = st['chest'] + V(side * 10.6 * k, -.5 - drop, -13 * B['length'])
        C.ball('covert', base, mid, (3.6 * k, 8.6 * k * min(1.2, f), 16 * k * B['length']), rot=rx(-9))
        for n in range(7):
            t = n / 6
            root = mid + V(side * (1.7 + .5 * (n % 2)), -1.5 - 3.6 * np.sin(np.pi * t * .8), (11 - 21 * t) * k)
            C.feather('covert', base + 1 + n % 3, root, V(-side * .05, -.34 + .2 * t, -1), (10 + 5 * t) * k * scale, 5.4 * f, V(side, .2, 0), thick=1.1)
    for row, (ln, wide, lift, count, drop_row) in enumerate(() if folded else ((19, 7.0, 1.2, 7, 7.0), (13, 6.2, 2.1, 6, 3.0), (9, 5.6, 3.0, 5, -.8))):
        for n in range(count):
            t = (n + .3 * (row % 2)) / (count - .4)
            way = trail(back_shut + V(0, -.04 * row, 0), back_open + V(.05 + t * .25, 0, 0))
            root = along(min(1, t)) + up * lift * (.4 + .6 * open_) + V(side * 1.2 * shut, -drop_row * shut, -3 * row * shut)
            C.feather('covert', base + 1 + (n + row) % 3, root, way, ln * scale * k, wide * f, up, thick=1.25)
    st.setdefault('wings', {})[i] = (sh, el, wr, tip, up)


# ------------------------------------------------------------------ tails
def tail_bustle(C, st, B):
    """The crane's drooping tertial plume."""
    pel = st['pelvis']
    for n, x in enumerate((-7, -4.5, -2, 0, 2, 4.5, 7)):
        root = pel + V(x * .8, 6 - abs(x) * .2, -3)
        way = V(x * .025, -.28 - .1 * (n % 2), -1)
        C.leaf('tail', root, way, (30 - abs(x)) * B['feather'], 7.0 * B['feather'], base=GEAR + 20)
        C.leaf('tail', root + way * 14 + V(0, 1.2, 0), way + V(0, -.45, 0), 15, 5.0, base=GEAR + 24)


def streamer(C, st, mat, root, way, length, sway, phase, width, eye=True):
    way = unit(way)
    prev = np.asarray(root, float)
    n = 7
    for j in range(1, n + 1):
        t = j / n
        nxt = root + way * length * t + V(sway * 9 * t * np.sin(phase + t * 4), -length * .3 * t * t + 2.5 * np.sin(phase + t * 6) * t, 0)
        nxt[1] = max(nxt[1], 3)
        d = nxt - prev
        C.leaf(mat, prev - d * .15, d, np.linalg.norm(d) * 1.45, width * (1 - .45 * t), base=GEAR + 20)
        prev = nxt
    if eye:
        C.leaf(mat, prev - way * 3, way + V(0, -.2, 0), 13, 9.5, base=GEAR + 28)


def tail_phoenix(C, st, B):
    tail_bustle(C, st, B)
    pel = st['pelvis']
    for n, x in enumerate((-1.0, -.45, 0, .45, 1.0)):
        streamer(C, st, 'tail', pel + V(x * 6, 7, -6), V(x * .65, .42 - abs(x) * .25, -1), 62 - abs(x) * 8, st['sway'], st['wag'] + n * 1.3, 5.4)


def tail_fan(C, st, B):
    pel = st['pelvis']
    spread = .55 + .45 * st['open']
    for n in range(11):
        a = (n - 5) / 5 * 1.25 * spread
        way = V(np.sin(a), .42 + .55 * np.cos(a) * spread, -.85)
        C.leaf('tail', pel + V(np.sin(a) * 4, 5, -7), way, 34 * B['feather'] * (1 - .12 * abs(a)), 8.6 * B['feather'], V(0, .5, 1), base=GEAR + 20)


def tail_stub(C, st, B):
    pel = st['pelvis']
    for n, x in enumerate((-4, -2, 0, 2, 4)):
        C.leaf('tail', pel + V(x, 3, -7), V(x * .06, -.1, -1), 17 * B['feather'], 6.6 * B['feather'], base=GEAR + 20)


TAILS = {'bustle': tail_bustle, 'phoenix': tail_phoenix, 'fan': tail_fan, 'stub': tail_stub}


# ------------------------------------------------------------------ crests and head gear
def crest_crown(C, st, B, at, ball, cone):
    """The crowned crane's golden burst of bristles."""
    for n in range(17):
        a, b = (n % 6) / 5 * 2 - 1, n // 6
        way = V(a * .95, 1.0 - .25 * abs(a) + b * .05, -.75 + b * .55)
        tip = V(a * 1.0, 4.5, -1.5 + b * 1.6) + unit(way) * (13.5 - b)
        cone('crest', CREST + n % 4, (a * 1.0, 4.5, -1.5 + b * 1.6), tip, .75, .4)
        ball('crest_tip', CREST + n % 4, tip, (1.2, 1.2, 1.2), .3)


def crest_plumes(C, st, B, at, ball, cone):
    """Long ear plumes that trail and lift with the wind."""
    for x in (-1, 1):
        for j, (dy, ln) in enumerate(((0, 18), (-2.4, 13))):
            root = at(x * 5, .2 + dy, -1)
            tail = at(x * 7.5, -1 + dy + 2 * np.sin(st['wag'] + j + x), -ln * .75)
            end = at(x * 8.5, -6 + dy + 3 * np.sin(st['wag'] + j + x + 1), -ln)
            C.leaf('crest', root, tail - root, np.linalg.norm(tail - root) * 1.25, 3.4, base=CREST)
            C.leaf('crest', tail, end - tail, np.linalg.norm(end - tail) * 1.4, 2.8, base=CREST + 2)


def crest_quill(C, st, B, at, ball, cone):
    for n in range(5):
        way = at(0, 13 + 2 * np.sin(n + st['wag']), -5 - n * 2.6) - at(0, 4, -n * .8)
        C.leaf('crest', at(0, 4, -n * .8), way, 17 - n * 1.6, 3.6, V(1, 0, 0), base=CREST)


def crest_antlers(C, st, B, at, ball, cone):
    for x in (-1, 1):
        cone('horn', CREST, (x * 2.6, 4, -1), (x * 7, 13, -4), 1.8, 1.3)
        cone('horn', CREST, (x * 7, 13, -4), (x * 8.5, 22, -2), 1.3, .3)
        cone('horn', CREST + 1, (x * 5.4, 9.8, -3), (x * 6, 14, 3), 1.0, .2)
        cone('horn', CREST + 1, (x * 7.4, 15, -3.4), (x * 14, 18, -7), 1.0, .2)


def crest_lotus(C, st, B, at, ball, cone):
    for n in range(8):
        a = n / 8 * 2 * np.pi
        cone('jewel' if n % 2 else 'trim', CREST + n % 2, (np.sin(a) * 1.5, 7, np.cos(a) * 1.5), (np.sin(a) * 6, 10.5, np.cos(a) * 6), 1.9, .4)
    ball('jewel', CREST + 3, (0, 10, 0), (2.4, 2.8, 2.4))


def crest_talisman(C, st, B, at, ball, cone):
    flap = 1.4 * np.sin(st['wag'])
    C.ball('paper', CREST + 4, at(flap * .3, -.5, 9.4), (3.2, 6.6, .9), rot=st['head_rot'])


CRESTS = {'none': None, 'golden_crown': crest_crown, 'ear_plumes': crest_plumes, 'quill_crest': crest_quill,
          'antlers': crest_antlers, 'lotus': crest_lotus, 'talisman': crest_talisman}


# ------------------------------------------------------------------ gear
def ring(C, mat, grp, c, axis, r, thick, n=15):
    axis = unit(axis)
    a = unit(np.cross(axis, V(1, 0, 0)) if abs(axis[0]) < .9 else np.cross(axis, V(0, 0, 1)))
    b = np.cross(axis, a)
    pts = [c + (a * np.cos(t) + b * np.sin(t)) * r for t in np.linspace(0, 2 * np.pi, n)]
    for p, q in zip(pts, pts[1:]):
        C.cone(mat, grp, p, q, thick, thick)
    return pts


def on_neck(st, B, t):
    line = st['neck_line']
    i = int(t * (len(line) - 2))
    return line[i], unit(line[i + 1] - line[i]), (6.2 - 3.0 * min(1, i / (len(line) * .55))) * B['neck']


def neck_beads(C, st, B):
    p, ax, r = on_neck(st, B, .3)
    for q in ring(C, 'wood', GEAR + 40, p, ax + V(0, 0, .5), r + 3.0, .5, 17)[:-1]:
        C.ball('wood', GEAR + 41, q + V(0, -max(0, q[2] - p[2]) * .5, 0), (2.1, 2.1, 2.1))


def neck_bell(C, st, B):
    p, ax, r = on_neck(st, B, .34)
    ring(C, 'cloth', GEAR + 40, p, ax, r + .7, 1.4)
    at = p + V(0, -5, r + 2.5)
    C.ball('trim', GEAR + 41, at, (3.8, 4.2, 3.8))
    C.ball('dark', GEAR + 42, at + V(0, -3.6, 1.6), (1.4, 1.4, 1.4))


def neck_scarf(C, st, B):
    p, ax, r = on_neck(st, B, .26)
    ring(C, 'cloth', GEAR + 40, p, ax, r + .8, 2.4)
    for k, x in enumerate((-1, 1)):
        streamer(C, st, 'cloth', p + V(x * r * .8, -1, -2), V(x * .8, .25, -1), 40 + 8 * k, .7, st['wag'] + k * 2, 6.0, eye=False)


def neck_torque(C, st, B):
    p, ax, r = on_neck(st, B, .2)
    ring(C, 'trim', GEAR + 40, p, ax, r + 1.0, 1.7)
    C.ball('jewel', GEAR + 41, p + V(0, -1, r + 2.6), (2.8, 2.8, 2.0))


def back_saddle(C, st, B):
    c = st['belly'] + V(0, 13.5 * B['body'], 1)
    C.ball('cloth', GEAR + 50, c, (11 * B['body'], 3.2, 12), blend=0)
    C.ball('wood', GEAR + 51, c + V(0, 3.4, 0), (6.5, 2.8, 8))
    for z in (-8, 8):
        C.ball('trim', GEAR + 52, c + V(0, 5.4, z), (4.8, 3.6, 2.0))


def back_banners(C, st, B):
    base = st['belly'] + V(0, 10 * B['body'], -4)
    for n, x in enumerate((-1, 0, 1)):
        top = base + V(x * 17, 34 + (x == 0) * 8, -10)
        C.cone('wood', GEAR + 50, base + V(x * 4, 0, 0), top, 1.1, 1.0)
        C.ball('trim', GEAR + 51, top, (2.2, 2.8, 2.2))
        for j in range(5):
            y = top + V(0, -3 - j * 3.6, 0)
            C.cone('cloth', GEAR + 53 + n, y + V(x or 1, 0, 0) * 1.5, y + V((x or 1) * 11, np.sin(st['wag'] + j * .8 + n) * 1.6, -1), 2.2, 2.0, blend=1.5)


def back_sutras(C, st, B):
    c = st['belly'] + V(0, 15 * B['body'], -2)
    for n, (y, z) in enumerate(((0, -5), (0, 4), (6.5, -.5))):
        C.cone('paper', GEAR + 50 + n, c + V(-12, y, z), c + V(12, y, z), 3.6, 3.6)
        for x in (-13, 13):
            C.ball('wood', GEAR + 54 + n, c + V(x, y, z), (2.0, 2.4, 2.4))


def back_censer(C, st, B):
    c = st['belly'] + V(0, 16 * B['body'], -2)
    C.ball('iron', GEAR + 50, c, (8, 6, 8))
    ring(C, 'trim', GEAR + 51, c + V(0, 4.2, 0), V(0, 1, 0), 7.2, 1.3)
    for x in (-5, 5):
        C.cone('iron', GEAR + 50, c + V(x, -3, 0), c + V(x * 1.5, -9, 0), 1.6, 1.0)
    for j in range(6):
        t = (j + st['wag'] / (2 * np.pi) * 1.0 % 1.0) / 6
        C.ball('cloud', GEAR + 56 + j % 3, c + V(np.sin(t * 9) * 5 * t, 6 + 30 * t, -8 * t), V(2.2, 2.2, 2.2) * (1 + 1.3 * t))


def back_swords(C, st, B):
    c = st['belly'] + V(0, 11 * B['body'], -3)
    for n, x in enumerate((-1, 1)):
        a, b = c + V(-x * 6, -1, 8), c + V(x * 15, 26, -12)
        C.cone('blade', GEAR + 50 + n, a, a + (b - a) * .62, 2.3, 1.7)
        C.cone('trim', GEAR + 53 + n, a + (b - a) * .62 + V(-3.4, x * 1.4, 0), a + (b - a) * .62 + V(3.4, -x * 1.4, 0), 1.2, 1.2)
        C.cone('wrap', GEAR + 55 + n, a + (b - a) * .64, b, 1.3, 1.3)
        C.ball('tassel', GEAR + 57 + n, b + V(0, -2.5, 0), (1.6, 3.4, 1.6))


def back_crystals(C, st, B):
    c = st['belly'] + V(0, 11 * B['body'], -2)
    for n, (x, z, h) in enumerate(((0, -3, 27), (-7, 3, 18), (7, 2, 19), (-4, -12, 15), (5, -11, 17))):
        a = c + V(x, 0, z)
        b = a + unit(V(x * .05, 1, z * .04 - .25)) * h
        C.cone('crystal', GEAR + 50 + n, a, a + (b - a) * .72, 3.6, 2.8)
        C.cone('crystal', GEAR + 50 + n, a + (b - a) * .72, b, 2.8, .1)


NECKS = {'none': None, 'beads': neck_beads, 'bell': neck_bell, 'scarf': neck_scarf, 'torque': neck_torque}
BACKS = {'none': None, 'saddle': back_saddle, 'banners': back_banners, 'sutras': back_sutras, 'censer': back_censer,
         'swords': back_swords, 'crystals': back_crystals}


def leg_gear(C, st, B, kind):
    for i in (0, 1):
        hip, ankle, foot = st['limbs'][i]
        d = foot - ankle
        k = B['leg']
        if kind == 'bands':
            for t in (.62, .74, .86):
                ring(C, 'trim', GEAR + 60 + i, ankle + d * t, d, 2.0 * k, .9, 9)
        elif kind == 'wraps':
            C.cone('wrap', GEAR + 60 + i, ankle + d * .3, ankle + d * .82, 2.7 * k, 2.4 * k)
        elif kind == 'greaves':
            C.cone('iron', GEAR + 60 + i, ankle + d * .08, ankle + d * .8, 3.4 * k, 2.6 * k)
            C.ball('trim', GEAR + 62 + i, ankle + V(0, 0, 2.2), (2.8 * k, 3.2 * k, 2.4 * k))
        elif kind == 'shackles':
            ring(C, 'iron', GEAR + 60 + i, ankle + d * .8, d, 2.9 * k, 1.3, 9)
            for n in range(5):
                q = ankle + d * .8 + V((-1 if i == 0 else 1) * (3 + n * 3.0), -n * 3.4, -n * 2.0)
                q[1] = max(q[1], 2.4)
                ring(C, 'iron', GEAR + 62 + n % 2, q, V(0, 0, 1) if n % 2 else V(1, 1, 0), 2.0, .7, 8)


GUARDS = ('none', 'bands', 'wraps', 'greaves', 'shackles')


def aura_pearl(C, st, B):
    t = st['wag']
    c = st['chest'] + V(np.sin(t) * 6 + 34, 34 + 3 * np.sin(t * 2), 14)
    C.ball('orb', GEAR + 70, c, (6.0, 6.0, 6.0))
    for n in range(4):
        C.cone('flame', GEAR + 71, c + V(0, 3, 0), c + V(np.sin(n * 1.7 + t) * 8 - 4, 11 + (n % 2) * 4, -5), 2.4, .1)


def aura_orbs(C, st, B):
    for n in range(3):
        a = st['wag'] + n * 2.094
        C.ball('orb', GEAR + 70 + n, st['belly'] + V(np.cos(a) * 40, 16 + np.sin(a * 2) * 5, np.sin(a) * 26), (4.2, 4.2, 4.2))


def aura_cloud(C, st, B):
    """A small puff under each foot, riding with it, as on the cats."""
    for i in (0, 1):
        foot = st['limbs'][i][2]
        for n, (dx, dz, r) in enumerate(((0, 3, 5.4), (-6, 0, 4.0), (6, 1, 4.2), (0, -5, 3.8), (3, 9, 3.2))):
            C.ball('cloud', GEAR + 72 + i, V(foot[0] + dx, max(2.5, foot[1] - 2 + .6 * np.sin(st['wag'] + n)), foot[2] + dz), (r, r * .65, r), blend=2)


def aura_halo(C, st, B):
    c = st['head_at'] + V(0, 2, -9)
    ring(C, 'trim', GEAR + 75, c, V(0, 0, 1), 15, 1.3, 27)
    for n in range(12):
        a = n / 12 * 2 * np.pi + st['wag'] / 12
        d = V(np.cos(a), np.sin(a), 0)
        C.cone('flame', GEAR + 76 + n % 2, c + d * 16.5, c + d * (21 + 2.5 * (n % 2)), 1.6, .1)


AURAS = {'none': None, 'pearl': aura_pearl, 'orbs': aura_orbs, 'cloud': aura_cloud, 'halo': aura_halo}
NECK_SHAPES = ('s_curve', 'straight', 'coiled', 'twin')

LAYERS = {
    'species': tuple(FRAMES_OF), 'body': tuple(FRAMES_OF), 'legs': tuple(FRAMES_OF), 'skull': tuple(FRAMES_OF),
    'build': tuple(BUILDS), 'neck_shape': NECK_SHAPES, 'beak': tuple(BEAKS), 'wings': tuple(WINGS), 'tail': tuple(TAILS),
    'crest': tuple(CRESTS), 'neck': tuple(NECKS), 'back': tuple(BACKS), 'guards': GUARDS, 'aura': tuple(AURAS),
}
SUPERNATURAL = {'neck_shape': {'coiled', 'twin'}, 'wings': {'cloud_sleeve', 'four'}, 'tail': {'phoenix'},
                'crest': {'antlers'}, 'aura': {'pearl', 'orbs', 'cloud', 'halo'}, 'back': {'crystals'}, 'beak': {'serrated'}}


def neck_curve(st, B, shape, twist=0.0):
    """The neck from chest to head. The head sits where the stance says; the shape decides the road there."""
    base = st['chest'] + V(0, 5 * B['body'], 7 * B['body'])
    reach = (st['head'] - st['neck_base']) * B['neck_len']
    end = st['chest'] + (st['neck_base'] - st['chest']) + reach + V(twist, 0, 0)
    d = end - base
    bow = st['bow']
    if shape == 'straight':
        p1, p2 = base + d * .35 + V(0, 1, 2), base + d * .7 + V(0, 2, 0)
    else:
        p1 = base + V(twist * .2, d[1] * .30 - 2, 17 * bow)
        p2 = end + V(-twist * .1, -d[1] * .42, -19 * bow - 3)
    line = bezier(base, p1, p2, end, 17)
    if shape == 'coiled':
        t = np.linspace(0, 1, len(line))
        line = line + np.stack([np.sin(t * 7.5 + st['wag'] * .0) * 9, np.zeros_like(t), np.cos(t * 7.5) * 3], 1) * (t * (1 - t) * 4)[:, None]
    return line, end


def build(spec, st):
    body, legs, skull = FRAMES_OF[spec['body']], FRAMES_OF[spec['legs']], FRAMES_OF[spec['skull']]
    B = dict(BUILDS[spec['build']])
    B['body'] *= body['body']
    B['length'] = body['length']
    B['legs'] = legs['legs']
    B['neck_len'] = body['neck']
    B['head'] = skull['head']
    st = dict(st)
    lift = (B['legs'] - 1) * 46
    st['neck_base'] = st['chest'] + V(0, 5, 7)
    for k in ('pelvis', 'belly', 'chest', 'neck_base', 'head'):
        st[k] = st[k] * V(1, 1, B['length']) + V(0, lift, 0)
    C = Crane()
    twin = spec['neck_shape'] == 'twin'
    necks = []
    for n, x in enumerate((-13, 13) if twin else (0,)):
        line, end = neck_curve(st, B, spec['neck_shape'], x)
        R = ry(st['yaw'] + x * 1.6) @ rz(st['roll'] - x * .7) @ rx(st['pitch'])
        necks.append((line, end + R @ V(0, .5, 3.0), R))
    st['neck_line'], st['head_at'], st['head_rot'] = necks[-1][0], necks[-1][1], necks[-1][2]
    torso(C, st, B)
    for i in (0, 1):
        leg(C, st, i, B)
    for n, (line, c, R) in enumerate(necks):
        neck(C, line, B, NECK2 if n else NECK)
        at, ball, cone = head(C, (c, R, B['head'] * 1.16), B, dict(spec, gape=st['gape']), HEAD2 if n else HEAD, spec['eye_size'])
        if CRESTS[spec['crest']]:
            CRESTS[spec['crest']](C, dict(st, head_rot=R), B, at, ball, cone)
    for i in (0, 1):
        wing(C, st, B, i, spec['wings'], st['open'], st['raise'], st['sweep'])
        if spec['wings'] == 'four':
            wing(C, st, B, i, 'four', max(.12, st['open'] * .9), -st['raise'] * .6 - 30, 26, scale=.62, drop=9)
    TAILS[spec['tail']](C, st, B)
    for table, key in ((NECKS, 'neck'), (BACKS, 'back'), (AURAS, 'aura')):
        if table[spec[key]]:
            table[spec[key]](C, st, B)
    if spec['guards'] != 'none':
        leg_gear(C, st, B, spec['guards'])
    heads = [(c, R, B['head'] * 1.16) for _, c, R in necks]
    return dict(C=C, st=st, B=B, heads=heads, necks=[n[0] for n in necks])
