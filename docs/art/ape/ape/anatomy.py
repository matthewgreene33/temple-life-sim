"""Foundation anatomy. One function per part; every part hangs on a few joints, so stances and,
later, body shapes and swap-in parts only have to move or replace those.

x = screen right from the front, y = up, z = forward, ground y = 0.
"""
import numpy as np
from tortoise.anatomy import Frame, rx, ry, rz

V = lambda *a: np.array(a, float)
# blend groups: parts in one group melt together, different groups keep a crisp edge
TORSO, HEAD, FACE, ARM_L, ARM_R, LEG_L, LEG_R, HAND_L, HAND_R, FOOT_L, FOOT_R, EYES = range(12)
FUR, LOCK = 11, 3.0


def unit(v):
    return v / np.linalg.norm(v)


def flow(a, b):
    """Frame whose +z runs a -> b, so fur lies along it."""
    z = unit(b - a)
    ref = V(0, 0, 1) if abs(z[2]) < .9 else V(0, 1, 0)
    y = unit(ref - z * (ref @ z))
    return Frame(np.stack([np.cross(y, z), y, z], 1), np.asarray(a, float))


DOWN = flow(V(0, 0, 0), V(0, -1, -.15)).R
I = np.eye(3)


class Sculpt:
    def __init__(self):
        self.prims, self.owner = [], []

    def add(self, mat, grp, kind, a, b, o, R, E, r1=0, r2=0, blend=0., amp=0.):
        self.prims.append(dict(kind=kind, grp=grp, blend=blend, pat=FUR if amp else 0, pamp=amp, psize=LOCK,
                               R=R.T, E=E.T, a=a, b=b, o=o, r1=r1, r2=r2))
        self.owner.append(mat)

    def ball(self, mat, grp, c, r, blend=0., amp=0., rot=I, flowR=DOWN):
        c = np.asarray(c, float)
        self.add(mat, grp, 0, c, V(*r), flowR.T @ c, flowR, rot, blend=blend, amp=amp)

    def cone(self, mat, grp, a, b, r1, r2, blend=0., amp=0.):
        a, b = np.asarray(a, float), np.asarray(b, float)
        f = flow(a, b)
        self.add(mat, grp, 1, a, b, V(0, 0, 0), f.R, f.R, r1, r2, blend=blend, amp=amp)


# ------------------------------------------------------------------ stances
FRAMES = 6                                                   # effects loop over six frames
STANCES = {
    'rest': dict(  # knuckles down, the natural great-ape stand
        pelvis=(0, 33, -19), belly=(0, 40, -9), chest=(0, 53, 1), hump=(0, 65, -6), head=(0, 68, 21), lean=14,
        arms=[((23, 59, 2), (34, 36, 0), (29, 13, 16), (.05, -1, .3), 'knuckle')] * 2,
        legs=[((11, 32, -19), (24, 23, -5), (21, 7, -19), 14)] * 2),
    'guard': dict(  # raised onto the hind legs, one palm out and one fist drawn back
        pelvis=(0, 36, -8), belly=(0, 46, -4), chest=(0, 62, 0), hump=(0, 73, -7), head=(0, 80, 14), lean=4,
        arms=[((22, 68, 0), (40, 55, -6), (34, 55, 17), (-.2, .45, 1), 'fist'),
              ((22, 68, 0), (36, 53, 17), (25, 57, 37), (-.2, 1, .2), 'palm')],
        legs=[((11, 34, -9), (27, 24, 3), (26, 7, -12), 20), ((11, 34, -7), (23, 25, 15), (22, 7, 4), 10)]),
}


# ------------------------------------------------------------------ parts
def torso(S, st, B):
    pel, belly, chest, hump = (V(*st[k]) for k in ('pelvis', 'belly', 'chest', 'hump'))
    S.ball('fur', TORSO, chest, np.multiply((23, 19, 17), B['chest']), amp=1.0)
    S.ball('fur', TORSO, hump, np.multiply((19, 12, 13), B['hump']), blend=7, amp=1.0)
    S.ball('fur', TORSO, belly, np.multiply((16, 15, 14), B['belly']), blend=8, amp=1.0)
    S.ball('fur', TORSO, pel, np.multiply((15, 12, 13), B['hips']), blend=8, amp=1.0)
    for x in (-1, 1):
        S.ball('fur', TORSO, hump + V(x * 11, -3, -3) * B['chest'], np.multiply((10, 9, 9), 1.0), blend=4, amp=1.0)          # shoulder blades
        S.ball('skin', TORSO, chest + V(x * 7.4, -1, 14.2) * B['chest'], np.multiply((8.4, 6.6, 3.8), 1.0), blend=1.6)      # pectorals


def arm(S, st, i, B, style='gorilla', hands='knuckled', grp_pair=None, shift=None, gloves=False, wrapped=False):
    side = -1 if i == 0 else 1
    grp, hgrp = grp_pair or ((ARM_R, HAND_R) if i == 0 else (ARM_L, HAND_L))
    m = V(side, 1, 1)
    sh, el, wr, aim, grip = st['arms'][i]
    sh, el, wr, aim = V(*sh) * m, V(*el) * m, V(*wr) * m, unit(V(*aim) * m)
    out = unit(V(side, .15, -.4))
    if shift is not None:
        sh, el, wr = sh + shift, el + shift, wr + shift
    A = ARMS[style]
    k = A['thick']
    el = el + V(side * A['bow'], 0, 0)
    wr = wr + V(side * A['bow'] * .6, 0, A['bow'] * .3)
    fk = k * A['fore']
    if grp_pair is None:
        st.setdefault('worn', {})[i] = (el, wr, k, fk)
    S.cone('fur', grp, sh, el, 9.6 * k, 7.0 * k, amp=1.0)
    S.prims[-1]['limb'] = 'upper'
    S.ball('fur', TORSO, sh + V(side * .5, 0, -1), np.multiply((11.5, 11, 11), k), blend=7, amp=1.0)            # deltoid
    S.ball('fur', grp, sh + (el - sh) * .52 + V(0, 0, 2.5), np.multiply((8.4, 9, 8.4), k), blend=4, amp=1.0)  # biceps
    S.prims[-1]['limb'] = 'upper'
    S.cone('fur', grp, el, el + (wr - el) * .45, 7.4 * k, 9.4 * fk, blend=2.5, amp=1.1)                 # ape forearm swells below the elbow
    S.cone('fur', grp, el + (wr - el) * .45, wr, 9.4 * fk, 5.8 * fk, blend=3, amp=1.1)
    for t, ln, r in ((.02, 11, 4.2), (.22, 10, 3.8), (.44, 9, 3.4), (.64, 7, 2.8)):            # hanging elbow fringe
        root = el + (wr - el) * t + out * 4.5 * k
        S.cone('fur', grp, root, root + (out * ln * .55 + V(0, -ln * .65, -ln * .25)) * B['shag'] * A['fringe'], r * k, .5, blend=1.2, amp=.5)
    if wrapped:
        wraps(S, grp, wr, el, aim, fk)
    if gloves:
        glove(S, hgrp, wr, aim, side)
    else:
        hand(S, hgrp, wr, aim, grip, side, hands)


def glove(S, grp, wr, aim, side):
    across = unit(np.cross(aim, V(0, 0, 1) if abs(aim[2]) < .8 else V(0, 1, 0))) * side
    mid = wr + aim * 9.5
    if mid[1] < 11.5:
        mid = V(mid[0], 11.5, mid[2])
    S.ball('glove', grp, mid, (11.2, 11.0, 11.2))
    S.ball('glove', grp, mid + aim * 4.5, (10.4, 10.2, 10.4), blend=4)
    # the thumb is its own lump on the inner side, standing clear so it outlines
    root = mid + across * 7.5 - aim * 7.0 + V(0, -1, 5)
    tip = mid + across * 8.5 + aim * 3.5 + V(0, 4.0, 8)
    S.cone('glove', grp + 20, root, tip, 3.8, 4.8)
    S.cone('cuff', grp + 22, wr - aim * 3.5, wr + aim * 2.0, 7.4, 7.8)


def wraps(S, grp, wr, el, aim, fk):
    back = unit(el - wr)
    for i in range(4):
        q = wr + back * (i * 3.4)
        r = (5.9 + i * .75) * fk + .9
        S.cone('wrap', grp + 24 + i % 2, q, q + back * 3.0, r, r + .4)


def hand(S, grp, wr, aim, grip, side, style):
    H = HANDS[style]
    z, ln, th = H['size'], H['long'], H['thick']
    across = unit(np.cross(aim, V(0, 0, 1) if abs(aim[2]) < .8 else V(0, 1, 0))) * side
    normal = unit(np.cross(across, aim)) * side
    if grip == 'knuckle' and normal[2] < 0:
        normal = -normal
    palm = wr + aim * 4.2 * z
    S.cone('skin', grp, wr, palm, 5.0 * z, 5.6 * z)
    S.ball('skin', grp, palm, np.multiply((6.0, 5.2, 5.4), z), blend=2)
    for n, k in enumerate((-1.5, -.5, .5, 1.5)):
        mat = f'finger{n}'
        base = palm + across * k * 3.15 * z + aim * 3.2 * z
        if grip == 'palm':                                  # open: straight fingers with a little curl
            mid = base + (aim * 4.6 + normal * .2) * z * ln
            tip = mid + (aim * 3.6 + normal * 1.1) * z * ln
        elif grip == 'knuckle':                             # rolled under, weight on the middle joints
            mid = base + (aim * 2.6 + normal * 1.6) * z * ln
            tip = mid + V(0, -.4, -4.0) * z * ln
        else:                                               # closed fist
            mid = base + (aim * 3.0 + normal * 1.2) * z * ln
            tip = mid + (-aim * 2.8 + normal * 2.2) * z
        S.cone(mat, grp, base, mid, 2.0 * z * th, 1.85 * z * th, blend=.4)
        S.cone(mat, grp, mid, tip, 1.85 * z * th, 1.45 * z * th, blend=.4)
        if H['claws']:
            d = unit(tip - mid)
            S.cone('claw', grp, tip, tip + d * 4.2 + V(0, -1.2, 0), 1.3, .25)
        else:
            S.ball('nail', grp, tip + unit(tip - mid) * .7 - normal * .7, (1.15, 1.15, 1.15))
    t0 = palm - (across * 5.2 + aim * 1.0) * z
    t1 = t0 + (-across * 1.6 + aim * 3.6 + normal * 1.6) * z
    t2 = t1 + (aim * 2.6 + normal * 1.2 + (across * 2.6 if grip != 'palm' else 0)) * z
    S.cone('skin', grp, t0, t1, 2.7 * z, 2.2 * z, blend=1.4)
    S.cone('skin', grp, t1, t2, 2.2 * z, 1.6 * z, blend=.4)
    S.cone('fur', grp, wr - aim * 2, wr + aim * 1.6 - normal * .6, 6.4, 5.2, amp=.8)             # fur cuff over the wrist


def leg(S, st, i, B, style='crouched', hands='knuckled'):
    G = LEGS[style]
    nails = 'claws' if HANDS[hands]['claws'] else 'nails'
    side = -1 if i == 0 else 1
    grp, fgrp = (LEG_R, FOOT_R) if i == 0 else (LEG_L, FOOT_L)
    m = V(side, 1, 1)
    hip, knee, ankle, toe = st['legs'][i]
    hip, knee, ankle = V(*hip) * m, V(*knee) * m, V(*ankle) * m
    knee = knee + V(side * G['bow'], 0, G['bow'] * .8)
    B = dict(B, limb=G['thick'], shag=G['fringe'])
    S.cone('fur', grp, hip, knee, 10.5 * B['limb'], 7.4 * B['limb'], amp=1.0)
    S.prims[-1]['limb'] = 'thigh'
    S.ball('fur', grp, hip + (knee - hip) * .3, np.multiply((10.5, 10.5, 11), B['limb']), blend=5, amp=1.0)
    S.prims[-1]['limb'] = 'thigh'
    S.cone('fur', grp, knee, ankle, 7.6 * B['limb'], 5.4 * B['limb'], blend=2.5, amp=1.0)
    S.ball('fur', grp, knee + (ankle - knee) * .32 + V(0, 0, -2.6), np.multiply((6.4, 7, 6.4), B['limb']), blend=3, amp=1.0)
    for t, ln in ((.45, 7), (.7, 8)):
        root = knee + (ankle - knee) * t + V(side * 3.5, 0, -2)
        S.cone('fur', grp, root, root + V(side * 2, -ln, -2) * B['shag'], 3.2, .5, blend=1.2, amp=.5)
    fwd = unit(V(side * np.sin(np.radians(toe)), 0, np.cos(np.radians(toe))))
    across = np.cross(V(0, 1, 0), fwd) * side
    heel = V(ankle[0], 3.6 + max(0.0, ankle[1] - 7), ankle[2])     # a lifted leg takes its foot with it
    ball = heel + fwd * 10 * G['foot']
    S.cone('skin', fgrp, ankle + V(0, -1, 0), heel, 4.6, 4.4)
    S.cone('skin', fgrp, heel, ball, 4.6, 3.6, blend=2)
    for k in (-.9, .1, 1.1, 2.0):
        base = ball + across * (k - .2) * 2.7
        tip = base + fwd * (6.2 - abs(k - .4) * .9) * G['foot'] + V(0, -1.0, 0)
        S.cone(f'finger{int(k + 1)}', fgrp, base, tip, 1.75, 1.45, blend=.4)
        if nails == 'claws':
            S.cone('claw', fgrp, tip, tip + fwd * 3.6 + V(0, -.9, 0), 1.15, .25)
        else:
            S.ball('nail', fgrp, tip + fwd * .7 + V(0, .7, 0), (1.0, 1.0, 1.0))
    t0 = heel + fwd * 4 - across * 3.6
    t1 = t0 + fwd * 4.6 - across * 3.8 + V(0, -.8, 0)
    S.cone('skin', fgrp, t0, t1, 2.7, 1.9, blend=1.2)
    S.ball('nail', fgrp, t1 + unit(t1 - t0) * .9 + V(0, .8, 0), (1.1, 1.0, 1.1))
    S.cone('fur', fgrp, ankle + V(0, 2.5, 0), ankle + V(0, -1.8, 0) + fwd, 5.8, 5.0, amp=.8)


ARMS = {  # thickness, forearm swell, elbow bowed out, hanging fringe
    'gorilla': dict(thick=1.0, fore=1.0, bow=0, fringe=1.0),
    'mauler': dict(thick=1.05, fore=1.38, bow=1, fringe=.7),
    'gibbon': dict(thick=.68, fore=.92, bow=8, fringe=.6),
    'orangutan': dict(thick=.86, fore=1.0, bow=4, fringe=1.65),
    'colossus': dict(thick=1.32, fore=1.18, bow=2, fringe=.8),
    'sinewy': dict(thick=.78, fore=1.25, bow=3, fringe=.25),
}
HANDS = {
    'knuckled': dict(size=1.0, long=1.0, thick=1.0, claws=False),
    'great_fists': dict(size=1.38, long=.92, thick=1.05, claws=False),
    'long_fingers': dict(size=.95, long=1.6, thick=.78, claws=False),
    'claws': dict(size=1.0, long=1.0, thick=1.0, claws=True),
}
LEGS = {
    'crouched': dict(thick=1.0, bow=0, foot=1.0, fringe=1.0),
    'pillar': dict(thick=1.45, bow=-2, foot=1.1, fringe=.6),
    'springer': dict(thick=.68, bow=9, foot=1.65, fringe=.5),
    'shaggy': dict(thick=.95, bow=0, foot=.95, fringe=2.2),
    'bandy': dict(thick=1.0, bow=15, foot=1.15, fringe=1.0),
    'stomper': dict(thick=1.2, bow=2, foot=1.55, fringe=1.3),
}


class Head:
    SCALE = 1.08

    def __init__(self, st):
        self.F = Frame(ry(st.get('turn', 0.0) * .55) @ rx(st['lean'] * .5), V(*st['head']))

    def ball(self, S, mat, grp, c, r, blend=0., amp=0., rot=I, local_flow=None):
        """Head parts keep head-local coordinates, so painted features stay put."""
        k = self.SCALE
        c, r = V(*c) * k, V(*r) * k
        R = self.F.R if local_flow is None else self.F.R @ local_flow
        o = c if local_flow is None else local_flow.T @ c
        S.add(mat, grp, 0, self.F.at(c), r, o, R, self.F.R @ rot, blend=blend, amp=amp)

    def cone(self, S, mat, grp, a, b, r1, r2, blend=0., amp=0.):
        k = self.SCALE
        S.cone(mat, grp, self.F.at(V(*a) * k), self.F.at(V(*b) * k), r1 * k, r2 * k, blend=blend, amp=amp)


BACK = flow(V(0, 0, 0), V(0, -.55, -1)).R                  # crown fur sweeps back and down
EYE_AT, EYE_R = V(4.5, 1.2, 8.8), V(2.5, 2.3, 2.3)


# ---------------------------------------------------------------- head layers
def skull(S, h):
    b = h.ball
    b(S, 'fur', HEAD, (0, 2.5, -3), (12.5, 12, 11.5), amp=.8, local_flow=BACK)
    b(S, 'fur', HEAD, (0, -4, -5), (11, 10, 9), blend=4, amp=.8, local_flow=BACK)              # thick nape
    # bare face mask around deep-set eyes, heavy brow
    for x in (-1, 1):
        b(S, 'face', FACE, (x * 4.6, .2, 5.2), (5.4, 5.6, 4.6), blend=2)
        b(S, 'face', FACE, (x * 7.2, -3.6, 5.6), (3.6, 3.8, 4.0), blend=2)
    b(S, 'face', FACE, (0, 0, 7), (3.2, 5, 4), blend=1.5)
    for x in (-1, 1):
        h.cone(S, 'face', FACE, (x * 9.2, 3.4, 7.2), (x * 4.4, 5.4, 10.4), 1.9, 2.5, blend=1.2)
        h.cone(S, 'face', FACE, (x * 4.4, 5.4, 10.4), (0, 4.0, 10.8), 2.5, 2.1, blend=1.2)
        h.cone(S, 'face', FACE, (x * 7, -1.6, 9.6), (x * 2.2, -1.5, 10.6), 1.0, 1.0, blend=.8)
        b(S, 'eye', EYES, (x * EYE_AT[0], EYE_AT[1], EYE_AT[2]), tuple(EYE_R))


def crown_sagittal(S, h):
    h.ball(S, 'fur', HEAD, (0, 11, -3), (5.5, 7.5, 8), blend=4, amp=.8, local_flow=BACK)
    for x, y, z, r in ((-4, 13, 0, 2.8), (0, 16, -2, 3.2), (4, 13, -1, 2.6)):
        h.cone(S, 'fur', HEAD, (x * .7, y - 6, z + 1), (x, y + 2, z - 8), r, .4, blend=1.5, amp=.4)


def crown_tuft(S, h):
    for x, y in ((-4, 20), (-1, 25), (2, 23), (5, 18)):
        h.cone(S, 'fur', HEAD, (x * .7, 10, 0), (x * 1.5, y, -8), 3.0, .3, blend=1.0, amp=.3)


def crown_mohawk(S, h):
    for n, (z, y) in enumerate(((7, 17), (3, 20), (-2, 21), (-7, 18), (-11, 12))):
        h.cone(S, 'fur', HEAD, (0, 9 - max(0, -z - 4), z), (0, y, z - 3), 3.0, .3, blend=1.0, amp=.3)


def muzzle(S, h, length=0.0, width=1.0, nose=True):
    b = h.ball
    b(S, 'face', FACE, (0, -6.8, 8.8 + length * .5), (8.2 * width, 5.4, 6.6 + length * .5), blend=2)
    if nose:
        b(S, 'face', FACE, (0, -3.2, 12.6 + length), (4.8 * width, 2.9, 3.4), blend=1.4)
        for x in (-1, 1):
            b(S, 'face', FACE, (x * 2.7, -3.7, 13.6 + length), (2.3, 1.9, 2.3), blend=.8)
    b(S, 'face', FACE, (0, -11.3, 7.6 + length * .4), (6.6 * width, 3.3, 6.0 + length * .4), blend=1.0)


def muzzle_broad(S, h):
    muzzle(S, h)


def muzzle_short(S, h):
    muzzle(S, h, -2.2, .9)


def muzzle_long(S, h):
    """Mandrill: a long snout with ridged cheeks either side of the nose."""
    muzzle(S, h, 4.6, .9)
    for x in (-1, 1):
        h.cone(S, 'ridge', FACE, (x * 4.4, -3.0, 11.5), (x * 4.8, -5.8, 16.4), 1.5, 1.9, blend=.5)
    h.cone(S, 'stripe', FACE, (0, 2.0, 11.2), (0, -3.6, 17.4), 1.0, 2.0, blend=.6)


def muzzle_snub(S, h):
    muzzle(S, h, -1.0, .95, nose=False)
    h.cone(S, 'face', FACE, (0, -4.2, 13.2), (0, -1.6, 16.6), 2.6, 1.2, blend=1.0)


def muzzle_proboscis(S, h):
    muzzle(S, h, 0.0, 1.0, nose=False)
    h.cone(S, 'face', FACE, (0, -.5, 10.5), (0, -5.5, 17.5), 2.4, 3.4, blend=1.0)
    h.cone(S, 'face', FACE, (0, -5.5, 17.5), (0, -13, 16.5), 3.4, 3.0, blend=1.0)


def ears(S, h, k=1.0, out=0.0):
    for x in (-1, 1):
        h.ball(S, 'skin', HEAD, (x * (12.8 + out), .5, -3.5), (2.6 * k, 4.3 * k, 3.1 * k))
        h.ball(S, 'hollow', HEAD, (x * (14.4 + out * 1.4), .3, -2.6), (1.0 * k, 2.4 * k, 1.6 * k))


def ears_small(S, h):
    ears(S, h)


def ears_big(S, h):
    for x in (-1, 1):
        h.ball(S, 'skin', HEAD, (x * 15, 1.5, -3), (3.4, 6.8, 2.2))
        h.ball(S, 'hollow', HEAD, (x * 16.2, 1.2, -1), (1.7, 4.0, 1.0))


def ears_pointed(S, h):
    ears(S, h)
    for x in (-1, 1):
        h.cone(S, 'skin', HEAD, (x * 13, 2, -3.5), (x * 19, 12, -6), 2.4, .3, blend=1.0)


def cheeks_ruff(S, h):
    for x in (-1, 1):
        for root, tip, r in (((8.5, -3, 0), (15.5, -10, -3), 3.8), ((8, -8, 1), (12, -17, -1), 3.4), ((10, 2, -3), (16, -2, -9), 3.2)):
            h.cone(S, 'fur', HEAD, (x * root[0], root[1], root[2]), (x * tip[0], tip[1], tip[2]), r, .4, blend=2, amp=.4)


def cheeks_pads(S, h):
    """Orangutan flanges: broad bare discs framing the face."""
    for x in (-1, 1):
        h.ball(S, 'skin', FOOT_R if False else HEAD, (x * 11.8, -2, 2.5), (5.4, 10.5, 3.2), blend=1.0)


def beard_long(S, h):
    for x, l in ((-4, 13), (-1.5, 21), (1.5, 19), (4, 14)):
        h.cone(S, 'mane', HEAD, (x, -12, 9), (x * 1.4, -12 - l, 11), 3.9, .8, blend=1.0, amp=.3)


def moustache(S, h):
    for x in (-1, 1):
        h.cone(S, 'mane', HEAD, (x * 2, -7, 15), (x * 11, -9, 13), 2.6, 2.5, blend=.6)
        h.cone(S, 'mane', HEAD, (x * 11, -9, 13), (x * 15, -20, 9), 2.5, .6, blend=.6)


def brows_long(S, h):
    for x in (-1, 1):
        h.cone(S, 'mane', HEAD, (x * 4, 6.5, 11), (x * 13, 7, 10), 2.3, 2.0, blend=.6)
        h.cone(S, 'mane', HEAD, (x * 13, 7, 10), (x * 19, -6, 5), 2.0, .5, blend=.6)


# ---------------------------------------------------------------- more head parts
def chain(S, h, mat, x, pts, radii, blend=.6, amp=0., grp=HEAD):
    for (a, b), r in zip(zip(pts, pts[1:]), zip(radii, radii[1:])):
        h.cone(S, mat, grp, (x * a[0], a[1], a[2]), (x * b[0], b[1], b[2]), *r, blend=blend, amp=amp)


def brows_heavy(S, h):
    for x in (-1, 1):
        chain(S, h, 'mane', x, ((1.5, 5.0, 12.0), (6, 6.8, 11.4), (11, 5.6, 8.8)), (2.6, 3.0, 2.0), grp=HEAD + 50)


def brows_arched(S, h):
    for x in (-1, 1):
        chain(S, h, 'mane', x, ((2, 6.0, 11.6), (6, 10.5, 11.0), (10, 10.0, 9.0), (14, 13.5, 6)), (1.8, 2.0, 1.7, .4), grp=HEAD + 50)


def brows_angry(S, h):
    for x in (-1, 1):
        chain(S, h, 'mane', x, ((1.2, 3.6, 12.6), (6, 7.0, 11.6), (12, 11.5, 8), (17, 17, 3)), (2.2, 2.7, 2.0, .4), grp=HEAD + 50)


def brows_bushy(S, h):
    for x in (-1, 1):
        for bx, by, tx, ty in ((3, 6, 5, 11), (6, 6.6, 10, 12), (9, 6, 14.5, 9.5), (10, 5, 16, 4)):
            chain(S, h, 'mane', x, ((bx, by, 11), (tx, ty, 9.5)), (2.4, .5), blend=1.0, grp=HEAD + 50)


def brows_flame(S, h):
    for x in (-1, 1):
        chain(S, h, 'mane', x, ((3, 6.0, 11.4), (10, 9.0, 10), (15, 17, 6), (13, 26, 2), (17, 31, 0)), (2.6, 2.8, 2.2, 1.4, .3), grp=HEAD + 50)


def brow_single(S, h):
    chain(S, h, 'mane', 1, ((-11, 5.4, 9), (-5, 7.0, 11.6), (0, 5.6, 12.6), (5, 7.0, 11.6), (11, 5.4, 9)), (1.6, 2.8, 3.0, 2.8, 1.6), grp=HEAD + 50)


def beard_forked(S, h):
    for x in (-1, 1):
        chain(S, h, 'mane', x, ((3, -12, 9), (8, -20, 10), (13, -29, 9)), (4.2, 3.0, .5), blend=1.0, amp=.3)


def beard_braid(S, h):
    for i in range(5):
        h.ball(S, 'mane', HEAD + 52 + i % 2, (0, -14.5 - i * 4.0, 10.5), (3.4 - i * .25, 2.8, 3.0 - i * .2))
    h.ball(S, 'trim', HEAD + 54, (0, -33.5, 10.5), (2.4, 1.8, 2.4))
    chain(S, h, 'mane', 1, ((0, -34, 10.5), (0, -40, 10.5)), (2.0, .4))


def beard_chin(S, h):
    for x, l in ((-6, 5), (-2.5, 8), (2.5, 8), (6, 5)):
        h.cone(S, 'mane', HEAD, (x * .8, -12, 8.5), (x * 1.3, -12 - l, 9), 3.2, .8, blend=1.6, amp=.4)


def moustache_curled(S, h):
    for x in (-1, 1):
        chain(S, h, 'mane', x, ((1, -6.5, 16), (8, -9.5, 15), (13.5, -7, 13), (14, -2.5, 12), (11.5, -2.5, 12.5)), (2.4, 2.1, 1.6, 1.2, .8))


def moustache_bristle(S, h):
    for x in (-1, 1):
        for y in (-4, -8, -12):
            chain(S, h, 'mane', x, ((3, -7, 15), (15, y + (y + 8) * .6, 12)), (1.5, .3), blend=.3)


def ears_tufted(S, h):
    ears(S, h)
    for x in (-1, 1):
        for tip in ((19, 12, -5), (21, 6, -6), (16, 14, -4)):
            chain(S, h, 'mane', x, ((13, 2, -3), tip), (2.2, .3), blend=.8, amp=.3)


def ears_ringed(S, h):
    ears(S, h, 1.15)
    for x in (-1, 1):
        ring = [(x * (14.6 + 0.6 * np.sin(a)), -5.6 - 3.2 * np.cos(a), -1.5 + 2.6 * np.sin(a)) for a in np.linspace(0, 2 * np.pi, 9)]
        for a, b in zip(ring, ring[1:]):
            h.cone(S, 'trim', HEAD + 56, a, b, .9, .9)


def hair_topknot(S, h):
    h.ball(S, 'mane', HEAD + 58, (0, 17, -4), (5.4, 5.4, 5.4), amp=.5)
    h.cone(S, 'cloth', HEAD + 59, (0, 12.5, -3.5), (0, 14.5, -4), 4.6, 4.2)
    chain(S, h, 'mane', 1, ((0, 20, -6), (3, 22, -13), (2, 14, -17)), (3.0, 2.2, .4), amp=.3)


def hair_long(S, h):
    for x in (-13, -8, -3, 3, 8, 13):
        chain(S, h, 'mane', 1, ((x * .7, 10, -2), (x * 1.3, 0, -6), (x * 1.5, -22 - (x % 5), 0)), (3.8, 4.2, .6), blend=1.2, amp=.5)


def hair_wild(S, h):
    for a in np.linspace(-1.9, 1.9, 9):
        chain(S, h, 'mane', 1, ((9 * np.sin(a), 8 * np.cos(a) + 2, -2), (23 * np.sin(a), 21 * np.cos(a) + 2, -7)), (3.6, .3), blend=1.0, amp=.4)


def horn_single(S, h):
    chain(S, h, 'horn', 1, ((0, 9, 7), (0, 19, 11), (0, 29, 9), (0, 35, 4)), (3.8, 2.7, 1.5, .3), blend=.4)


def horns_ram(S, h):
    for x in (-1, 1):
        pts = [(9 + 7 * np.sin(t * .5), 8 + 9 * np.sin(t), -5 + 9 * (np.cos(t) - 1) * .6 + t) for t in np.linspace(0, 4.6, 10)]
        chain(S, h, 'horn', x, pts, np.linspace(4.2, .9, 10), blend=.3)


def horns_antler(S, h):
    for x in (-1, 1):
        chain(S, h, 'horn', x, ((6, 10, -2), (13, 20, -3), (16, 30, -2), (22, 36, -1)), (2.8, 2.2, 1.6, .5))
        chain(S, h, 'horn', x, ((13, 20, -3), (11, 27, 3)), (1.8, .4))
        chain(S, h, 'horn', x, ((16, 30, -2), (13, 39, -4)), (1.5, .4))


def bamboo_hat(S, h):
    for n, (y, r) in enumerate(((11.5, 21), (13.5, 16), (15.5, 11), (17.5, 6.5), (19.5, 2.5))):
        h.ball(S, 'straw', HEAD + 60, (0, y, -2), (r, 1.9, r), blend=1.2)


def plumes(S, h):
    """The Monkey King's two long pheasant feathers on a gold band."""
    circlet(S, h)
    for x in (-1, 1):
        pts = ((4, 11, 7), (10, 27, 4), (21, 38, -4), (34, 40, -14), (42, 31, -22))
        chain(S, h, 'feather', x, pts, (1.6, 2.6, 2.6, 2.0, .6), grp=HEAD + 61)
        h.ball(S, 'trim', HEAD + 62, (x * 5, 12, 7), (3.0, 3.0, 2.0))


def lotus(S, h):
    for a in np.linspace(0, 2 * np.pi, 7)[:-1]:
        h.cone(S, 'petal', HEAD + 63, (8, 13, 1), (8 + 6 * np.cos(a), 14.5 + 1.5 * np.sin(a), 1 + 6 * np.sin(a)), 1.6, 2.4, blend=.4)
    h.ball(S, 'trim', HEAD + 64, (8, 15, 1), (2.4, 2.4, 2.4))


def crystal_crown(S, h):
    for x, z, y in ((-10, 2, 19), (-5, 7, 23), (0, 8, 28), (5, 7, 23), (10, 2, 19)):
        h.cone(S, 'crystal', HEAD + 65 + (x % 2), (x * .8, 8.5, z), (x * 1.25, y, z - 1), 2.8, .3)


def muzzle_baboon(S, h):
    muzzle(S, h, 5.4, .82)


def throat_sac(S, h):
    h.ball(S, 'skin', HEAD + 67, (0, -16.5, 6), (8.4, 7.0, 7.0))


# ---------------------------------------------------------------- body layers
def saddle(S, st, B):
    pass                                                              # painted, see paint.py


def tail_long(S, st, B):
    p = V(*st['pelvis'])
    pts = [p + V(0, 0, -10), p + V(8, -14, -27), p + V(22, -16, -30), p + V(32, -2, -24), p + V(29, 9, -18)]
    for (a, b), r in zip(zip(pts, pts[1:]), ((5.0, 4.2), (4.2, 3.4), (3.4, 2.7), (2.7, 1.2))):
        S.cone('fur', LEG_L, a, b, *r, blend=1.5, amp=.6)


def tail_stub(S, st, B):
    p = V(*st['pelvis'])
    S.cone('fur', TORSO, p + V(0, 2, -11), p + V(0, -4, -19), 5, 2, blend=3, amp=.8)


def tail_of(S, st, pts, radii, mat='fur', grp=LEG_L, amp=.6):
    p = V(*st['pelvis'])
    pts = [p + V(*q) for q in pts]
    for (a, b), r in zip(zip(pts, pts[1:]), zip(radii, radii[1:])):
        S.cone(mat, grp, a, b, *r, blend=1.5, amp=amp)


def tail_curled(S, st, B):
    pts = [(0, 0, -10), (10, -6, -26), (22, 6, -30)]
    pts += [(26 + 10 * np.sin(t), 24 - 12 * np.cos(t) * (1 - t / 12), -30 + t) for t in np.linspace(0, 4.8, 8)]
    tail_of(S, st, pts, np.linspace(5, 1.6, len(pts)))


def tail_tufted(S, st, B):
    tail_of(S, st, ((0, 0, -10), (10, -16, -26), (26, -14, -27), (33, 2, -22)), (3.6, 2.8, 2.2, 1.8))
    tail_of(S, st, ((33, 2, -22), (35, 10, -20), (33, 20, -17)), (5.6, 4.6, .5), mat='mane')


def tail_twin(S, st, B):
    for x, g in ((1, LEG_L), (-1, LEG_R)):
        tail_of(S, st, ((0, 0, -10), (x * 14, -10, -26), (x * 30, 0, -26), (x * 34, 18, -18), (x * 27, 28, -14)), (4.6, 3.8, 3.0, 2.2, .8), grp=g)


def shoulder_points(st):
    chest = V(*st['hump'])
    return [(x, chest + V(x * 20, 6, -4)) for x in (-1, 1)]


def tufts_shoulder(S, st, B):
    for x, c in shoulder_points(st):
        for d, r in (((14, 12, -6), 4.4), ((17, 3, -8), 4.0), ((9, 18, -9), 4.0), ((15, -7, -7), 3.4)):
            S.cone('mane', TORSO, c, c + V(x * d[0], d[1], d[2]), r, .3, blend=1.0, amp=.5)


def tufts_arms(S, st, B):
    for i, side in ((0, -1), (1, 1)):
        el, wr, k, fk = st['worn'][i]
        out = unit(V(side, .1, -.5))
        for t, ln in ((0, 17), (.2, 16), (.42, 14), (.62, 12), (.8, 9)):
            root = el + (wr - el) * t + out * 5 * fk
            S.cone('mane', ARM_R if i == 0 else ARM_L, root, root + out * ln * .75 + V(0, -ln * .45, -ln * .3), 3.6 * k, .3, blend=.8, amp=.5)


def tufts_spine(S, st, B):
    for i, t in enumerate(np.linspace(0, 1.15, 9)):
        for a, f in ((0, 1.0), (-.28, .7), (.28, .7)):
            root, d = on_back(st, B, t, a)
            ln = (13 + 17 * np.sin(t * 2.4)) * f
            S.cone('mane', TORSO + 110 + i % 3, root, root + unit(d + V(0, .5, -.55)) * ln, 4.8 * f, .3, blend=1.0, amp=.5)


def cloud(S, st, B):
    """The somersault cloud under the feet."""
    for n, a in enumerate(np.linspace(0, 2 * np.pi, 13)[:-1]):
        r = (11.5, 8.0, 9.5)[n % 3]
        q = V(33 * np.sin(a), r * .55, 27 * np.cos(a) - 2)
        S.ball('cloud', TORSO + 100 + n % 2, q, (r, r * .72, r), blend=1.5)
        S.ball('cloud', TORSO + 100 + n % 2, q + V(5 * np.cos(a), r * .5, -5 * np.sin(a)), (r * .55, r * .55, r * .55), blend=1.5)


def spirit_orbs(S, st, B):
    c = V(*st['chest'])
    for n, (x, y, z, r) in enumerate(((-45, 26, -4, 5.0), (44, 33, -8, 4.2), (-33, 48, -14, 3.2), (40, -2, 6, 3.6), (22, 54, -10, 2.6))):
        S.ball('orb', TORSO + 102 + n, c + V(x, y + 4 * np.sin(B['phase'] + n * 1.4), z), (r, r, r))


def scarf(S, st, B):
    c = V(*st['chest'])
    ring = [c + V(np.sin(a) * 17 * B['chest'][0], 10 - 4 * np.cos(a), np.cos(a) * (19 if np.cos(a) > 0 else 12) + 2 + (3 if B.get('gi') else 0))
            for a in np.linspace(0, 2 * np.pi, 15)]
    for a, b in zip(ring, ring[1:]):
        S.cone('cloth', TORSO + 40, a, b, 3.4, 3.4)
    p = ring[1]
    S.cone('cloth', TORSO + 41, p, p + V(10, -12, 6), 3.4, 3.0)
    S.cone('cloth', TORSO + 41, p + V(10, -12, 6), p + V(21, -13, 0), 3.0, 1.4)


def bell(S, st, B):
    c = V(*st['chest'])
    lift = 3 if B.get('gi') else 0
    for a, b in ((V(-13, 11, 14), V(0, -5, 23)), (V(13, 11, 14), V(0, -5, 23))):
        S.cone('wood', TORSO + 40, c + a + V(0, 0, lift), c + b + V(0, 0, lift), 1.3, 1.3)
    q = c + V(0, -11, 24 + lift)
    S.ball('trim', TORSO + 42, q, (6.0, 6.2, 5.4))
    S.cone('trim', TORSO + 42, q + V(0, -4, 0), q + V(0, -5.5, 0), 6.8, 6.8)
    S.ball('belt', TORSO + 43, q + V(0, -1, 5.0), (1.4, 2.6, 1.0))


def torque(S, st, B):
    c = V(*st['chest'])
    lift = 3 if B.get('gi') else 0
    pts = [c + V(t * 16, 11 - 14 * (1 - t * t), 14 + 10 * (1 - t * t) + lift) for t in np.linspace(-1, 1, 11)]
    for a, b in zip(pts, pts[1:]):
        S.cone('trim', TORSO + 40, a, b, 2.3, 2.3)
    S.ball('guru', TORSO + 41, pts[5] + V(0, -2, 1.5), (3.6, 4.0, 2.6))


def tiger_kilt(S, st, B):
    p = V(*st['belly'])
    w, d = B['belly'][0], B['belly'][2]
    ring = [p + V(np.sin(a) * 18.5 * w, -7, np.cos(a) * 16.5 * d) for a in np.linspace(0, 2 * np.pi, 17)]
    for a, b in zip(ring, ring[1:]):
        S.cone('tiger', TORSO + 33, a, b, 3.6, 3.6)
    for k, a in enumerate(np.linspace(0, 2 * np.pi, 13)[:-1]):
        root = p + V(np.sin(a) * 18.5 * w, -8, np.cos(a) * 16.5 * d)
        S.cone('tiger', TORSO + 34 + k % 2, root, root + V(np.sin(a) * 4, -15 - 3 * (k % 2), np.cos(a) * 4), 5.4, 2.2)
    S.ball('trim', TORSO + 36, p + V(0, -7, 18 * d), (3.8, 3.4, 2.4))


def rope(S, st, B):
    p = V(*st['belly'])
    for row, dy in enumerate((-3.5, -8)):
        ring = [p + V(np.sin(a) * 18.4 * B['belly'][0], dy, np.cos(a) * 16.4 * B['belly'][2]) for a in np.linspace(0, 2 * np.pi, 19)]
        for i, (a, b) in enumerate(zip(ring, ring[1:])):
            S.cone('straw', TORSO + 33 + i % 2, a, b, 2.2, 2.2)
    k = p + V(7, -6, 16 * B['belly'][2])
    for dx in (0, 5):
        S.cone('straw', TORSO + 35, k, k + V(dx, -17, 4), 1.8, 1.4)


def robe(S, st, B):
    """A monk's kasaya: over the far shoulder and across the chest, one arm left bare, with a gold border."""
    c, belly, pel = V(*st['chest']), V(*st['belly']), V(*st['pelvis'])
    n = len(S.prims)
    for p, own in list(zip(S.prims[:n], S.owner[:n])):
        g = p['grp']
        if (g == TORSO and own in ('fur', 'skin')) or (g == ARM_L and own == 'fur' and p.get('limb') == 'upper'):
            q = dict(p, pat=0, pamp=0, grp=TORSO + 30)
            if p['kind'] == 0:
                q['b'] = p['b'] + 1.9
            else:
                q['r1'], q['r2'] = p['r1'] + 1.9, p['r2'] + 1.9
            S.prims.append(q)
            S.owner.append('robe')
    w, d = B['belly'][0], B['belly'][2]
    for k, a in enumerate(np.linspace(-1.9, 1.9, 9)):
        root = belly + V(np.sin(a) * 16.5 * w, -6, np.cos(a) * 15 * d)
        S.cone('robe', TORSO + 30, root, root + V(np.sin(a) * 5, -17 - 3 * (k % 2), np.cos(a) * 5), 5.0, 4.0, blend=3)


def vest(S, st, B):
    n = len(S.prims)
    for p, own in list(zip(S.prims[:n], S.owner[:n])):
        if p['grp'] == TORSO and own in ('fur', 'skin'):
            q = dict(p, pat=0, pamp=0, grp=TORSO + 30)
            if p['kind'] == 0:
                q['b'] = p['b'] + 1.7
            else:
                q['r1'], q['r2'] = p['r1'] + 1.7, p['r2'] + 1.7
            S.prims.append(q)
            S.owner.append('vest')


def drips(S, st, spec):
    """Living Ink runs off whatever it covers: a neck of liquid widening into a drop, as on the Mantis."""
    wet = {k for k in ('coat', 'skin') if spec['materials'].get(k) == 'living_ink'}
    if not wet:
        return

    beat = phase_of(spec)

    def hang(p, ln, r):
        ln = ln * (1 + .22 * np.sin(beat + p[0] * .4))
        mid, tip = p + V(0, -ln * .6, 0), p + V(0, -ln, 0)
        if tip[1] < 2:
            return
        S.cone(mat, TORSO + 120, p, mid, r * 1.15, r * .45, blend=1)
        S.cone(mat, TORSO + 120, mid, tip, r * .45, r * .7, blend=1)
        S.ball(mat, TORSO + 120, tip, (r * .85, r * 1.15, r * .85), blend=.6)

    mat = 'drip' if 'coat' in wet else 'drip_skin'
    belly, chest = V(*st['belly']), V(*st['chest'])
    if 'coat' in wet:
        for i, (el, wr, k, fk) in st['worn'].items():
            for t, ln, r in ((-.02, 16, 2.6), (.3, 11, 2.2), (.62, 14, 2.4)):
                hang(el + (wr - el) * t + V(0, -7.0 * fk, 0), ln, r)
        for x, ln in ((-15, 13), (-5, 9), (8, 17), (17, 8)):
            hang(belly + V(x, -10, 6), ln, 2.3)
        for x, ln in ((-24, 12), (24, 15)):
            hang(chest + V(x * 1.0, -7, 0), ln, 2.3)
    else:
        for i, (el, wr, k, fk) in st['worn'].items():
            hang(wr + V(0, -2, 5), 10, 2.0)
    head = V(*st['head'])
    hang(head + V(-4, -13, 9), 12, 2.0)
    hang(head + V(5, -12, 9), 7, 1.8)


# ---------------------------------------------------------------- supernatural
def horns_curved(S, h):
    for x in (-1, 1):
        pts = ((6, 9, 0), (15, 15, -2), (17, 25, 0), (12, 32, 4))
        for (a, b), r in zip(zip(pts, pts[1:]), ((3.6, 2.7), (2.7, 1.7), (1.7, .3))):
            h.cone(S, 'horn', HEAD, (x * a[0], a[1], a[2]), (x * b[0], b[1], b[2]), *r, blend=.4)


def horns_crown(S, h):
    for x, z, y in ((-8, 3, 22), (0, 7, 29), (8, 3, 22)):
        h.cone(S, 'horn', HEAD, (x * .85, 9, z), (x * 1.2, y, z - 1), 3.4, .3, blend=.3)


# ---------------------------------------------------------------- accessories, one per area
def headband(S, h):
    pts = [(-11.8, 6.5, -1), (-8.5, 8, 7), (0, 8.6, 10.6), (8.5, 8, 7), (11.8, 6.5, -1)]
    for a, b in zip(pts, pts[1:]):
        h.cone(S, 'cloth', HEAD, a, b, 1.7, 1.7)
    h.cone(S, 'cloth', HEAD, (11, 6, -4), (18, -6, -12), 2.0, .8)


def circlet(S, h):
    pts = [(-11.8, 7, -1), (-8.5, 9, 7), (0, 9.6, 10.8), (8.5, 9, 7), (11.8, 7, -1)]
    for a, b in zip(pts, pts[1:]):
        h.cone(S, 'trim', HEAD, a, b, 1.2, 1.2)
    for x in (-6, 0, 6):
        h.cone(S, 'trim', HEAD, (x, 9.4, 9.6), (x * 1.2, 15 - abs(x) * .4, 9), 1.5, .3)


def beads(S, st, B):
    """A monk's mala: separate round wooden beads, one big jade guru bead and a tassel."""
    c = V(*st['chest'])
    wide, deep = B['chest'][0], B['chest'][2]
    for i in range(13):
        t = (i - 6) / 6
        u = 1 - t * t
        q = c + V(t * 18 * wide, 11 - 20 * u, (13 + 11 * u) * deep + (3 if B.get('gi') else 0))
        S.ball('wood', TORSO + 40 + i % 2, q, (3.1, 3.1, 3.1))
    low = c + V(0, -14, 24 * deep + (3 if B.get('gi') else 0))
    S.ball('guru', TORSO + 42, low, (4.6, 4.6, 4.2))
    S.cone('cloth', TORSO + 43, low + V(0, -4, 0), low + V(0, -12, 0), 1.3, 3.0)


def sash(S, st, B):
    p = V(*st['belly']); g = 1.0
    ring = [p + V(np.sin(a) * 17.6, -5, np.cos(a) * 15.6) * g for a in np.linspace(0, 2 * np.pi, 15)]
    for a, b in zip(ring, ring[1:]):
        S.cone('cloth', TORSO + 12, a, b, 2.8, 2.8)
    f = p + V(-6, -6, 16) * g
    S.cone('cloth', TORSO + 12, f, f + V(-3, -12, 3), 2.8, 2.4)
    S.cone('cloth', TORSO + 12, f + V(-3, -12, 3), f + V(-2, -22, 3), 2.4, 1.6)
    S.ball('trim', TORSO + 12, f + V(1, 1, 2), (3.4, 3.4, 2.4))


def gi(S, st, B):
    """A training gi cut from the body underneath it, so it fits any trunk, arm or leg. The open
    collar and lapels are painted (paint.py)."""
    worn = []
    for p, own in zip(S.prims, S.owner):
        g = p['grp']
        trunk = g == TORSO and own in ('fur', 'skin')
        upper = g in (ARM_L, ARM_R) and own == 'fur' and p.get('limb') == 'upper'
        thigh = g in (LEG_L, LEG_R) and own == 'fur' and p.get('limb') == 'thigh'
        if trunk or upper or thigh:
            q = dict(p, pat=0, pamp=0, grp=TORSO + 30 if (trunk or upper) else TORSO + 31)
            if p['kind'] == 0:
                q['b'] = p['b'] + 1.7
            else:
                q['r1'], q['r2'] = p['r1'] + 1.7, p['r2'] + 1.7
            worn.append(q)
    for q in worn:
        S.prims.append(q)
        S.owner.append('gi')
    p = V(*st['belly'])
    ring = [p + V(np.sin(a) * 18.6 * B['belly'][0], -6, np.cos(a) * 17 * B['belly'][2]) for a in np.linspace(0, 2 * np.pi, 17)]
    for a, b in zip(ring, ring[1:]):
        S.cone('belt', TORSO + 32, a, b, 2.4, 2.4)
    knot = p + V(0, -6, 17.6 * B['belly'][2])
    S.ball('belt', TORSO + 33, knot, (3.6, 3.2, 3.0))
    for x in (-1, 1):
        S.cone('belt', TORSO + 34, knot + V(x * 1.5, -1, 1), knot + V(x * 6, -14, 3), 2.2, 1.9)

BODIES = {  # the trunk only: chest, hump, belly and hips. Arms and legs are their own layers.
    name: dict(chest=np.array(c, float), hump=np.array(h, float), belly=np.array(b, float), hips=np.array(p, float))
    for name, c, h, b, p in (
        ('silverback', (1, 1, 1), (1, 1, 1), (1, 1, 1), (1, 1, 1)),
        ('barrel', (1.18, 1.1, 1.15), (1.05, 1.0, 1.05), (1.22, 1.1, 1.2), (1.1, 1.05, 1.1)),
        ('lean', (.86, .9, .84), (.82, .8, .82), (.72, .9, .74), (.82, .9, .84)),
        ('pot_belly', (.95, .92, .95), (.85, .85, .9), (1.3, 1.2, 1.4), (1.12, 1.0, 1.1)),
        ('humped', (1.0, 1.0, 1.0), (1.2, 1.75, 1.25), (.9, .95, .9), (.92, .95, .92)))}


# ---------------------------------------------------------------- things that grow from the back
def on_back(st, B, t, a, sink=3.0):
    """A point on the back and the way out of it: t runs hips (0) to shoulders (1), a rolls round the
    spine (0 = straight out the back). Roots are sunk in, so nothing floats or looks stuck on."""
    pel, belly, chest, hump = (V(*st[k]) for k in ('pelvis', 'belly', 'chest', 'hump'))
    hulls = ((chest, np.multiply((23, 19, 17), B['chest'])), (hump, np.multiply((19, 12, 13), B['hump'])),
             (belly, np.multiply((16, 15, 14), B['belly'])), (pel, np.multiply((15, 12, 13), B['hips'])),
             *((V(x * st['arms'][i][0][0], *st['arms'][i][0][1:]) + V(x * .5, 0, -1), np.array((11.5, 11, 11))) for i, x in ((0, -1), (1, 1))))
    u = unit(hump - pel)
    n = V(0, .6, -1)
    n = unit(n - u * (n @ u))
    d = n * np.cos(a) + V(1, 0, 0) * np.sin(a)
    at = pel + (hump - pel) * t
    reach = next((r for r in np.arange(48, 0, -.5) if any(np.sum(((at + d * r - c) / e) ** 2) <= 1 for c, e in hulls)), 8.0)
    return at + d * (reach - sink), d


def grow(d, up=.6, back=0.0):
    return unit(d + V(0, up, -back))


def spike(S, mat, grp, root, way, length, r, swell=.62):
    """A faceted prism: widest part way up, then a point."""
    mid = root + way * length * swell
    S.cone(mat, grp, root, mid, r * .72, r)
    S.cone(mat, grp, mid, root + way * length, r, .3)


def flame_mane(S, st, B):
    """One body of fire: thick overlapping tongues from the hips over both shoulders, each curling
    up and back, with loose embers above."""
    for n, (t, a, ln, r) in enumerate((
            (1.12, 0, 54, 9.5), (1.1, -.55, 48, 8.5), (1.1, .55, 50, 8.5), (1.12, -1.15, 46, 8.5), (1.12, 1.15, 43, 8.5),
            (1.15, -1.75, 34, 7.5), (1.15, 1.75, 36, 7.5), (.95, -1.5, 30, 7.0), (.95, 1.5, 28, 7.0),
            (.82, -.3, 44, 9.0), (.82, .3, 40, 9.0), (.78, -.95, 32, 7.5), (.78, .95, 34, 7.5), (.55, 0, 38, 8.5),
            (.52, -.6, 28, 7.0), (.52, .6, 30, 7.0), (.3, -.2, 28, 7.0), (.3, .35, 24, 6.0), (.08, 0, 20, 5.5))):
        root, d = on_back(st, B, t, a)
        flare = V(np.sin(a) * .75, 0, 0)                      # side tongues lick outward past the arms
        way = unit(grow(d, 1.25, .2) + flare)
        beat = B['phase'] + n * 2.1
        ln *= 1 + .13 * np.sin(beat)
        lick = V(np.sin(beat + 1.3), 0, .5 * np.cos(beat)) * ln * .075
        side = V(1 if n % 2 else -1, 0, 0)
        p1 = root + way * ln * .42 + side * ln * .11
        p2 = p1 + unit(way + V(0, .8, 0)) * ln * .34 - side * ln * .14 + lick
        tip = p2 + unit(way + V(0, 1.2, -.2)) * ln * .30 + side * ln * .08 + lick * 1.6
        S.cone('flame', TORSO + 130, root, p1, r, r * .70, blend=4)
        S.cone('flame', TORSO + 130, p1, p2, r * .70, r * .38, blend=3)
        S.cone('flame', TORSO + 130, p2, tip, r * .38, .25, blend=2)
    for t, a, lift, r in ((1.1, -.4, 56, 2.0), (1.0, .7, 45, 1.7), (.7, .1, 50, 1.4), (.9, -1.2, 36, 1.5), (.45, .6, 38, 1.2)):
        root, d = on_back(st, B, t, a)
        rise = (B['phase'] / (2 * np.pi) + lift * .137) % 1.0
        q = root + grow(d, 1.3, .3) * (lift - 16 + 26 * rise) + V(3 * np.sin(B['phase'] + lift), 0, 0)
        r *= 1.1 - .6 * rise
        S.cone('flame', TORSO + 131, q, q + V(1.0, r * 2.6, -.8), r, .2)


def stone_growth(S, st, B):
    """Boulders half sunk in the shoulders and spine, moss in the seams."""
    for k, (t, a, r) in enumerate(((1.05, -.75, 11), (1.1, .65, 9.5), (.85, -.1, 10), (.9, -1.35, 7.5), (.62, .5, 8), (.45, -.35, 7), (.25, .1, 5.5), (1.15, -1.7, 10), (1.15, 1.65, 8.5))):
        root, d = on_back(st, B, t, a, sink=r * .45)
        S.ball('growth', TORSO + 140 + k % 3, root + d * r * .35, (r, r * .82, r * .92))
        spike(S, 'growth', TORSO + 140 + k % 3, root + d * r * .5, grow(d, .7, .15), r * 1.5, r * .5)
        S.ball('moss', TORSO + 143 + k % 2, root + d * r * .15 + V(r * .55, -r * .25, 0), (r * .55, r * .4, r * .55))


def back_crystals(S, st, B):
    """A cluster breaking out of a rocky crust, big in the middle, splinters round the edge."""
    main = ((1.05, 0, 48, 9.0), (1.0, -.65, 38, 7.5), (1.02, .7, 34, 7.0), (.75, -.15, 36, 7.5), (.72, .55, 27, 6.0),
            (.68, -.85, 25, 5.5), (.45, .1, 27, 6.0), (.2, -.2, 17, 4.5), (1.15, -1.55, 31, 7.0), (1.15, 1.5, 28, 6.5))
    for k, (t, a, ln, r) in enumerate(main):
        root, d = on_back(st, B, t, a, sink=5)
        way = unit(grow(d, .75, .15) + V(np.sin(a) * .25, 0, 0))
        spike(S, 'crystal', TORSO + 150 + k, root, way, ln, r)
        S.ball('crust', TORSO + 160 + k % 2, root + d * 2.5, (r * 1.25, r * .7, r * 1.15))
        for side, f in ((-1, .46), (1, .34)):
            spike(S, 'crystal', TORSO + 162 + k, root + V(side * r * .9, 0, side * 2.0), unit(way + V(side * .55, -.05, side * .15)), ln * f, r * .42)


def back_quills(S, st, B):
    """A porcupine coat: rows of long quills raked back over the whole of the back."""
    for row, (t, ln) in enumerate(((1.15, 30), (.98, 36), (.8, 34), (.62, 29), (.44, 24), (.26, 19), (.08, 15))):
        spread = 1.35 - .08 * row
        count = 9 - row % 2
        for k, a in enumerate(np.linspace(-spread, spread, count)):
            root, d = on_back(st, B, t, a, sink=2)
            way = unit(d * .75 + V(np.sin(a) * .5, .95 - .05 * row, -.55))
            length = ln * (1 - .22 * abs(a) / spread) * (1.0 if (k + row) % 3 else .78)
            S.cone('quill', TORSO + 170 + (k + row * 3) % 6, root, root + way * length, 1.9, .2)


def back_banners(S, st, B):
    """Opera general's back flags, held in a lacquered frame and strapped over the shoulders."""
    frame, d = on_back(st, B, .92, 0, sink=1)
    frame = frame + d * 3
    S.ball('wood', TORSO + 180, frame, (12, 11, 4.6))
    S.ball('trim', TORSO + 181, frame + d * 4.6, (4.2, 4.2, 2.4))
    for x in (-1, 1):
        shoulder, _ = on_back(st, B, 1.12, x * .7, sink=-1.5)
        chest = V(*st['chest']) + V(x * 13 * B['chest'][0], 6, 17 * B['chest'][2] + (2 if B.get('gi') else 0))
        low = V(*st['belly']) + V(-x * 7, 0, 15.5 * B['belly'][2] + (2 if B.get('gi') else 0))
        for a, b in ((frame, shoulder), (shoulder, chest), (chest, low)):
            S.cone('belt', TORSO + 182, a, b, 2.0, 2.0)
    for n, (lean, length) in enumerate(((-1.05, 45), (-.40, 54), (.40, 54), (1.05, 45))):
        root = frame + V(lean * 8, 4, -2 - abs(lean))
        way = unit(V(lean * .75, 1, -.28))
        top = root + way * length
        S.cone('wood', TORSO + 184 + n, root, top, 1.7, 1.5)
        S.ball('trim', TORSO + 188 + n, top + way * 2.5, (2.8, 3.8, 2.8))
        out = unit(V(np.sign(lean), -.12, -.05))
        for k in range(8):                                    # a pennant: rows that shorten toward the foot
            at = top - way * (1.5 + k * 3.9)
            S.cone('banner', TORSO + 192 + n, at, at + out * (29 - k * 2.9), 3.1, 2.1, blend=2.0)
        S.cone('trim', TORSO + 196 + n, top + out * .5, top + out * 30, 1.5, 1.1)


def back_mushrooms(S, st, B):
    """An old growth: a mossy bed along the back with broad caps standing out of it."""
    for k, (t, a) in enumerate(((1.08, -.45), (1.05, .5), (.82, -.05), (.82, -1.0), (.62, .65), (.55, -.4), (.35, .15), (1.0, 1.15))):
        root, d = on_back(st, B, t, a, sink=3)
        S.ball('moss', TORSO + 200, root + d * 1.5, (9.5, 5.5, 9.0), blend=4)
    for k, (t, a, ln, r) in enumerate(((1.05, -.5, 24, 15), (1.0, .55, 31, 13), (.72, -.1, 17, 12), (.85, -1.15, 11, 8), (.55, .7, 12, 9),
                                       (.4, -.4, 9, 7.5), (1.15, .05, 12, 7), (.2, .15, 6, 5.5), (1.15, -1.65, 17, 11), (1.15, 1.7, 12, 9))):
        root, d = on_back(st, B, t, a, sink=3)
        way = grow(d, .9, .05)
        mid = root + way * ln * .55 + V(np.sin(a) * 2.5, 0, 0)
        top = root + way * ln + V(np.sin(a) * 3.0, 1.5, 0)
        S.cone('stem', TORSO + 201 + k, root, mid, r * .36, r * .27, blend=1.5)
        S.cone('stem', TORSO + 201 + k, mid, top, r * .27, r * .25, blend=1.5)
        S.ball('gills', TORSO + 210 + k, top + V(0, -.6, 0), (r * .82, r * .18, r * .82))
        S.ball('cap', TORSO + 220 + k, top + V(0, r * .2, 0), (r, r * .48, r))
        S.ball('cap', TORSO + 220 + k, top + V(0, r * .46, 0), (r * .62, r * .34, r * .62), blend=3)


# ---------------------------------------------------------------- face accessories
MUZZLE_REACH = {'mandrill': 4.6, 'baboon': 5.4, 'chimpanzee': -2.2, 'orangutan': -2.2, 'macaque': -2.2, 'snub_nosed': -1.0}


def hair_forelock(S, h):
    crown_sagittal(S, h)
    chain(S, h, 'mane', 1, ((0, 13, 3), (1, 15, 12), (5, 9, 15), (7, 4, 14)), (3.6, 3.4, 2.2, .3), blend=1.0, amp=.4, grp=HEAD + 70)


def hair_bangs(S, h):
    for x in (-9, -5.4, -1.8, 1.8, 5.4, 9):
        chain(S, h, 'mane', 1, ((x * .8, 13, 4), (x, 10.5, 11), (x * 1.08, 6.6, 12.6)), (2.8, 2.6, .7), blend=.8, amp=.4, grp=HEAD + 71)


def muttonchops(S, h):
    for x in (-1, 1):
        chain(S, h, 'mane', x, ((11, 1, 1), (13, -7, 5), (10, -13, 7)), (3.6, 5.2, 2.2), blend=1.5, amp=.6, grp=HEAD + 72)
        chain(S, h, 'mane', x, ((13, -7, 5), (19, -12, 1)), (4.0, .4), blend=1.0, amp=.5, grp=HEAD + 72)


def cheek_fluff(S, h):
    for x in (-1, 1):
        for y, z, r in ((-4, 4, 4.8), (-8.5, 3, 4.0), (-2, -1, 4.2)):
            h.ball(S, 'mane', HEAD + 73, (x * 12, y, z), (r, r, r * .85), blend=2, amp=.9)


def cheek_whiskers(S, h):
    for x in (-1, 1):
        for y in (3, -2, -7):
            chain(S, h, 'mane', x, ((10, y, 3), (23, y * 1.7 + 1, -1)), (2.6, .2), blend=.6, amp=.3, grp=HEAD + 74)


def mouth_z(h):
    return 15.2 + h.reach


def fangs(S, h):
    z = mouth_z(h)
    for x in (-1, 1):
        chain(S, h, 'ivory', x, ((3.6, -8.4, z - .4), (4.0, -13.6, z)), (1.5, .2), blend=.2, grp=HEAD + 75)


def tusks(S, h):
    z = mouth_z(h)
    for x in (-1, 1):
        chain(S, h, 'ivory', x, ((4.8, -10, z - 1.5), (8.6, -8.4, z), (10, -3.4, z - .6)), (2.0, 1.4, .25), blend=.2, grp=HEAD + 76)


def grass_stalk(S, h):
    z = mouth_z(h)
    chain(S, h, 'stalk', 1, ((2.5, -9.4, z - 1), (11, -12, z + 3), (18, -11, z + 2)), (.9, .75, .6), grp=HEAD + 77)
    chain(S, h, 'seed', 1, ((18, -11, z + 2), (23, -9, z + 1)), (1.9, .4), grp=HEAD + 78)


def pipe(S, h):
    z = mouth_z(h)
    chain(S, h, 'wood', 1, ((2.5, -9.4, z - 1), (8, -13, z + 3), (13, -13.5, z + 4)), (1.0, 1.0, 1.3), grp=HEAD + 79)
    chain(S, h, 'wood', 1, ((13, -14, z + 4), (13.6, -9.5, z + 4)), (2.2, 2.9), grp=HEAD + 80)
    h.ball(S, 'ember', HEAD + 81, (13.6, -8.8, z + 4), (1.9, .9, 1.9))
    for dx, dy, r in ((1.5, -3.5, 1.3), (3.5, .5, 1.8), (2.0, 5.5, 2.3)):
        h.ball(S, 'smoke', HEAD + 82, (13.6 + dx, dy, z + 3), (r, r, r))


def tongue_out(S, h):
    z = mouth_z(h)
    chain(S, h, 'tongue', 1, ((0, -9.6, z - 2.5), (1.2, -13, z + .4), (2.0, -15.5, z + .6)), (2.2, 2.4, 1.9), grp=HEAD + 83)


def ring_of(S, h, mat, grp, c, rx_, ry_, r, plane='xy'):
    pts = [(c[0] + rx_ * np.cos(a), c[1] + ry_ * np.sin(a), c[2]) for a in np.linspace(0, 2 * np.pi, 13)]
    for a, b in zip(pts, pts[1:]):
        h.cone(S, mat, grp, a, b, r, r)


def eyepatch(S, h):
    h.ball(S, 'leather', HEAD + 84, (4.7, 1.3, 11.4), (3.7, 3.5, 1.8))
    chain(S, h, 'leather', 1, ((-12.5, 8.5, -1), (-7, 8.0, 10), (2.0, 4.0, 12.8), (7.0, -.5, 12.2), (11, -2.5, 5), (13, -2, -3)),
          (.85,) * 6, grp=HEAD + 85)


def spectacles(S, h):
    for x in (-1, 1):
        ring_of(S, h, 'trim', HEAD + 86, (x * 4.7, .9, 13.4), 3.4, 3.2, .7)
        chain(S, h, 'trim', x, ((8.1, 1.4, 13.2), (12.6, 2.0, 5), (13.6, 1.6, -2)), (.6, .6, .6), grp=HEAD + 86)
    chain(S, h, 'trim', 1, ((-1.4, 2.0, 14.0), (0, 2.8, 14.2), (1.4, 2.0, 14.0)), (.55, .55, .55), grp=HEAD + 86)


def sunglasses(S, h):
    """Big dark wraparound shades: flat lenses, a heavy top bar, arms back to the ears."""
    for x in (-1, 1):
        h.ball(S, 'shades', HEAD + 92, (x * 4.9, 1.0, 13.6), (4.7, 3.3, 1.3))
        chain(S, h, 'leather', x, ((8.8, 3.2, 13.0), (13.0, 3.2, 5), (14.0, 2.4, -2)), (.95, .95, .95), grp=HEAD + 93)
    chain(S, h, 'leather', 1, ((-9.4, 3.6, 13.6), (-4.5, 4.2, 14.8), (0, 3.8, 14.8), (4.5, 4.2, 14.8), (9.4, 3.6, 13.6)),
          (1.05,) * 5, grp=HEAD + 93)


def blindfold(S, h):
    pts = ((-13, -1.5, -3), (-10, .2, 8), (-5, 1.8, 12.0), (0, 2.4, 12.8), (5, 1.8, 12.0), (10, .2, 8), (13, -1.5, -3))
    for a, b in zip(pts, pts[1:]):
        h.cone(S, 'cloth', HEAD + 87, a, b, 2.5, 2.5)
    for tip in ((19, -9, -9), (17, -13, -4)):
        chain(S, h, 'cloth', 1, ((13, 1.5, -5), tip), (1.9, .9), grp=HEAD + 88)


def forehead_jewel(S, h):
    ring_of(S, h, 'trim', HEAD + 90, (0, 8.4, 11.4), 2.6, 3.0, .6)
    h.ball(S, 'jewel', HEAD + 91, (0, 8.4, 11.6), (2.0, 2.4, 1.4))


# ---------------------------------------------------------------- effects that come with a material
# The Mantis effects (flames, icicles, arcs, boils, rocks, thicket, ribs, mist, shadow), hung on the Ape.
def limb_points(st, ts=(.15, .55)):
    """(point, outward) along each forearm."""
    for i, (el, wr, k, fk) in st['worn'].items():
        side = -1 if i == 0 else 1
        for t in ts:
            yield el + (wr - el) * t, unit(V(side, .25, -.25)), 8.5 * fk


def effects(S, st, B, spec):
    on = {spec['materials'].get(k) for k in ('coat', 'skin')}
    veils = []                                                   # mist and shadow: soft, see-through
    head = V(*st['head'])
    back = lambda pts: [on_back(st, B, t, a) for t, a in pts]
    if on & {'living_flame', 'fire'}:
        big = spec['materials'].get('coat') not in ('living_flame', 'fire')     # else the back fire is already there
        spots = [(q, d, 24, 4.6) for q, d in back(((1.12, -.9), (1.12, .9), (1.0, 0), (.7, -.45), (.7, .45), (.35, 0)))] if big else []
        spots += [(q + d * r * .8, d, 14, 3.0) for q, d, r in limb_points(st)]
        spots += [(head + V(0, 14, -4), V(0, 1, -.3), 16, 3.6)] if big else []
        for n, (q, d, h, w) in enumerate(spots):
            side = V(1 if n % 2 else -1, 0, 0)
            way = unit(d * .55 + V(0, 1, -.1))
            beat = B['phase'] + n * 1.9
            h *= 1 + .18 * np.sin(beat)
            mid = q + way * h * .45 + side * h * .10 + V(np.sin(beat + 1.2) * h * .08, 0, 0)
            tip = mid + V(0, h * .55, -h * .12) - side * h * .12 + V(np.sin(beat + 2.4) * h * .16, 0, 0)
            S.cone('fx_flame', TORSO + 240, q, mid, w, w * .7, blend=2)
            S.cone('fx_flame', TORSO + 240, mid, tip, w * .7, .2, blend=2)
            S.cone('fx_flame', TORSO + 241, q + side * w * .7, q + side * w * 2.0 + V(0, h * .55, 0), w * .5, .15)
            S.ball('fx_hot', TORSO + 242, tip + V(2 * side[0], h * (.05 + .5 * ((B['phase'] / (2 * np.pi) + n * .31) % 1.0)), 0), (1.1, 1.4, 1.1))
    if on & {'ice', 'pure_ice'}:
        hangs = [(q + V(0, -r * .85, 0), ln) for (q, d, r), ln in zip(limb_points(st, (.0, .3, .6, .85)), (13, 8, 11, 6) * 2)]
        hangs += [(V(*st['belly']) + V(x, -12, 7), ln) for x, ln in ((-13, 10), (-4, 7), (8, 12), (15, 6))]
        hangs += [(head + V(x, -13, 9), ln) for x, ln in ((-5, 9), (0, 6), (5, 8))]
        for n, (q, ln) in enumerate(hangs):
            ln = min(ln, q[1] - 2)
            if ln > 2:
                S.cone('fx_ice', TORSO + 243 + n % 3, q, q + V(0, -ln * 1.3 if q[1] > ln * 1.3 + 2 else -ln, 0), 2.7, .15)
        for q, d in back(((1.12, -1.1), (1.12, 1.1), (.9, 0))):
            for k, (dx, ln) in enumerate(((0, 17), (-4, 10), (4, 11))):
                spike(S, 'fx_ice', TORSO + 246 + k, q + V(dx, 0, 0), unit(d + V(dx * .06, .7, 0)), ln, 2.8)
    if 'thunder' in on:
        roots = back(((1.12, -1.2), (1.12, 1.2)))                 # two bolts off the shoulders, no more
        for n, (q, d) in enumerate(roots):
            out = unit(d + V(0, .55, 0))
            across = unit(np.cross(out, V(0, 0, 1)) + V(.001, 0, 0)) * (1 if n % 2 else -1)
            p0 = q
            if np.sin(B['phase'] * 2 + n * 2.9) < -.2:        # and they are dark much of the time
                continue
            for k, (f, z) in enumerate(((5, 4), (10, -3), (17, 3.5), (23, -1))):
                p1 = q + out * f + across * z * np.cos(B['phase'] * (1 + k % 2) + n * 2.3 + k)
                S.cone('fx_arc', TORSO + 249, p0, p1, 1.25 - k * .2, 1.05 - k * .2)
                p0 = p1
    if 'plague' in on:
        spots = back(((1.1, -.8), (1.05, .6), (.85, .0), (.65, -.6), (.45, .35))) + [(q + d * (r - 2.5), d) for q, d, r in limb_points(st, (.2, .6))]
        for n, (q, d) in enumerate(spots):
            for dx, dy, r in ((0, 0, 5.8), (4.6, 2.2, 3.6), (-3.4, -2.8, 3.0)):
                S.ball('fx_boil', TORSO + 250 + n % 4, q + d * 3.0 + V(dx, dy, 0), (r, r, r), blend=.4)
    if on & {'stone', 'stone_slab'}:
        spots = [(q, d, 7.5) for q, d in back(((1.12, -1.0), (1.12, .9), (.9, -.15), (.6, .35)))]
        spots += [(q + d * (r - 3), d, 4.8) for q, d, r in limb_points(st, (.1, .55))]
        for n, (q, d, r) in enumerate(spots):
            g = TORSO + 255 + n % 4
            S.ball('fx_rock', g, q + d * r * .4, (r, r * .75, r * .9))
            S.ball('fx_rock', g, q + d * r * .5 + V(r * .7, r * .35, 0), (r * .6, r * .55, r * .6))
    if 'blossoming_thicket' in on:
        spots = back(((1.12, -1.3), (1.12, 1.3), (1.12, -.4), (1.12, .45), (.9, 0), (.75, -.7), (.7, .7), (.45, .1)))
        spots += [(q + d * (r - 1), d) for q, d, r in limb_points(st, (.0, .35, .7))] + [(head + V(x, 11, -2), unit(V(x, 8, -2))) for x in (-9, 9)]
        for n, (q, d) in enumerate(spots):
            stem = q + unit(d + V(0, .7, 0)) * (6 + n % 3 * 2.5)
            S.cone('fx_stem', TORSO + 260, q, stem, 1.4, .9)
            for k, (dx, dz) in enumerate(((3.6, 0), (-3.6, 0), (0, 3.4), (.5, -3.4))):
                S.ball('fx_leaf', TORSO + 261 + (n + k) % 3, stem + V(dx, -.8 + k % 2, dz), (3.6, 1.5, 2.4))
            if n % 3 != 1:
                top = stem + V(0, 2.6, 1.6)
                for a in np.linspace(0, 2 * np.pi, 6)[:-1]:
                    S.ball('fx_petal', TORSO + 264 + n % 2, top + V(np.cos(a) * 2.4, np.sin(a) * 2.4, 0), (1.9, 1.9, 1.3), blend=.3)
                S.ball('fx_pollen', TORSO + 266, top + V(0, 0, 1.2), (1.3, 1.3, 1.3))
    if 'living_bone' in on:                                      # ribs and a ridge of spine outside the hide
        chest, belly = V(*st['chest']), V(*st['belly'])
        for row, (c, e) in enumerate(((chest + V(0, 5, 0), (24.5, 19, 18.5)), (chest + V(0, -5, -1), (23, 18, 17.5)), (belly, (18.5, 16, 15.5)))):
            for x in (-1, 1):
                pts = [c + V(x * np.sin(a) * e[0] * B['chest'][0], -5 * np.sin(a * .5), np.cos(a) * e[2] * B['chest'][2])
                       for a in np.linspace(.35, 2.5, 9)]
                for a, b in zip(pts, pts[1:]):
                    S.cone('fx_bone', TORSO + 268 + row, a, b, 1.8, 1.8)
                    lo = V(0, -2.6, -.5)
                    S.cone('fx_gap', TORSO + 276 + row, a + lo, b + lo, 1.9, 1.9)
        for t in np.linspace(.05, 1.12, 9):
            q, d = on_back(st, B, t, 0, sink=1)
            S.cone('fx_bone', TORSO + 271, q, q + unit(d + V(0, .4, 0)) * 11, 3.4, .5)
        for i, (el, wr, k, fk) in st['worn'].items():                 # long bones down the outside of each forearm
            side = V((-1 if i == 0 else 1) * 8.6 * fk, 0, 3.5)
            a, b = el + side, el + (wr - el) * .85 + side * .9
            S.cone('fx_bone', TORSO + 272 + i, a, b, 2.1, 2.1)
            for end in (a, b):
                S.ball('fx_bone', TORSO + 272 + i, end, (3.5, 3.5, 3.5), blend=1)

    for name, material, height in (('fx_mist', 'mist', 0), ('fx_shadow', 'living_darkness', 1)):
        if material in on:
            chest = V(*st['chest'])
            cloud_at = [(-33, 4, -6, 11), (34, 8, -10, 10), (-29, -26, 6, 9), (30, -30, 2, 10), (-16, 27, -20, 10), (17, 32, -22, 9),
                        (0, 36, -26, 8), (-40, -44, -2, 8), (39, -45, -4, 8)]
            for n, (x, y, z, r) in enumerate(cloud_at):
                q = chest + V(x + 3.5 * np.sin(B['phase'] + n * 1.7), y + height * 4 + 2.0 * np.cos(B['phase'] + n), z)
                q[1] = max(q[1], 3.0)
                out = np.sign(x) if x else 1.0
                veils += [(name, q, r * 1.5, r * .5),
                          (name, q + V(out * r * .9, r * .55, 0), r * .8, r * .42),
                          (name, q + V(-out * r * .8, -r * .4, 0), r * .9, r * .36)]
    return veils


# a head is a face shape; ears, hair, whiskers and horns are their own choices
HEADS = {
    'gorilla': (muzzle_broad, cheeks_ruff),
    'orangutan': (muzzle_short, cheeks_pads),
    'chimpanzee': (muzzle_short,),
    'mandrill': (muzzle_long, cheeks_ruff),
    'snub_nosed': (muzzle_snub, cheeks_ruff),
    'proboscis': (muzzle_proboscis, cheeks_ruff),
    'baboon': (muzzle_baboon, cheeks_ruff),
    'macaque': (muzzle_short, cheeks_ruff),
    'howler': (muzzle_broad, throat_sac),
}
HEAD_LAYERS = {
    'ears': {'small': ears_small, 'big': ears_big, 'pointed': ears_pointed, 'tufted': ears_tufted, 'gold_rings': ears_ringed},
    'hair': {'crest': crown_sagittal, 'smooth': None, 'spikes': crown_tuft, 'mohawk': crown_mohawk, 'topknot': hair_topknot,
             'long_mane': hair_long, 'wild': hair_wild, 'forelock': hair_forelock, 'bangs': hair_bangs},
    'beard': {'none': None, 'long': beard_long, 'forked': beard_forked, 'braided': beard_braid, 'chin_tuft': beard_chin},
    'moustache': {'none': None, 'long': moustache, 'curled': moustache_curled, 'bristles': moustache_bristle},
    'brows': {'none': None, 'long': brows_long, 'heavy': brows_heavy, 'arched': brows_arched, 'angry': brows_angry,
              'bushy': brows_bushy, 'flame': brows_flame, 'one_brow': brow_single},
    'cheek_fur': {'none': None, 'muttonchops': muttonchops, 'fluffy': cheek_fluff, 'whiskers': cheek_whiskers},
    'mouth': {'none': None, 'fangs': fangs, 'tusks': tusks, 'grass_stalk': grass_stalk, 'pipe': pipe, 'tongue_out': tongue_out},
    'eyewear': {'none': None, 'sunglasses': sunglasses, 'eyepatch': eyepatch, 'spectacles': spectacles, 'blindfold': blindfold},
    'jewellery': {'none': None, 'forehead_jewel': forehead_jewel},
    'horns': {'none': None, 'curved': horns_curved, 'crown': horns_crown, 'single': horn_single, 'ram': horns_ram, 'antlers': horns_antler},
    'headwear': {'none': None, 'headband': headband, 'circlet': circlet, 'bamboo_hat': bamboo_hat, 'king_plumes': plumes,
                 'lotus': lotus, 'crystal_crown': crystal_crown},
}
BODY_LAYERS = {
    'tail': {'none': None, 'long': tail_long, 'stub': tail_stub, 'curled': tail_curled, 'tufted': tail_tufted, 'twin': tail_twin},
    'tufts': {'none': None, 'shoulders': tufts_shoulder, 'arms': tufts_arms, 'spine': tufts_spine},
    'aura': {'none': None, 'flame_mane': flame_mane, 'cloud': cloud, 'spirit_orbs': spirit_orbs},
    'growth': {'none': None, 'stone': stone_growth},
}
ACCESSORIES = {          # order matters: clothes are cut from what is already there
    'outfit': {'none': None, 'gi': gi, 'monk_robe': robe, 'vest': vest},
    'back': {'none': None, 'banners': back_banners, 'quills': back_quills, 'mushrooms': back_mushrooms, 'crystals': back_crystals},
    'neck': {'none': None, 'beads': beads, 'scarf': scarf, 'bell': bell, 'torque': torque},
    'waist': {'none': None, 'sash': sash, 'tiger_kilt': tiger_kilt, 'rope': rope},
}
LAYERS = {
    'head': list(HEADS), 'eyes': ['amber', 'brown', 'pale', 'green', 'blind', 'blood', 'sapphire', 'ruby', 'topaz', 'amethyst'], 'body': list(BODIES),
    'arms': list(ARMS), 'hands': list(HANDS), 'legs': list(LEGS),
    **{k: list(v) for k, v in {**HEAD_LAYERS, **BODY_LAYERS, **ACCESSORIES}.items()},
    'marks': ['none', 'scar', 'war_paint', 'opera_mask', 'freckles'],
    'gloves': ['none', 'boxing', 'wraps'], 'saddle': ['none', 'silverback'], 'arm_count': ['two', 'four'], 'stance': list(STANCES),
}
SUPERNATURAL = {'horns': {'curved', 'crown', 'single', 'ram', 'antlers'}, 'eyes': {'sapphire', 'ruby', 'topaz', 'amethyst'},
                'aura': {'flame_mane', 'cloud', 'spirit_orbs'}, 'growth': {'stone'}, 'arm_count': {'four'}, 'tail': {'twin'},
                'back': {'mushrooms', 'crystals'}, 'headwear': {'crystal_crown'}}


def shaped(st, B):
    """Only the shoulder and hip width follow the trunk; limb lengths and poses do not change."""
    wide = lambda p, k: (p[0] * k, p[1], p[2])
    out = {k: st[k] for k in ('pelvis', 'belly', 'chest', 'hump', 'head', 'lean')}
    out['turn'] = st.get('turn', 0.0)
    out['arms'] = [(wide(sh, B['chest'][0]), wide(el, 1 + (B['chest'][0] - 1) * .7), wr, aim, grip) for sh, el, wr, aim, grip in st['arms']]
    out['legs'] = [(wide(hip, B['hips'][0]), knee, ankle, toe) for hip, knee, ankle, toe in st['legs']]
    return out


def phase_of(spec):
    """Where the effects are in their loop: one turn per animation, or six frames when standing."""
    if spec.get('anim'):
        from .motion import ANIMS
        return 2 * np.pi * spec.get('frame', 0) / ANIMS[spec['anim']][0]
    return 2 * np.pi * spec.get('frame', 0) / FRAMES


def build(spec):
    if spec['materials'].get('coat') in ('living_flame', 'fire'):      # a burning coat always burns off the back
        spec = dict(spec, aura='flame_mane', back='none')
    B = dict(BODIES[spec['body']], shag=1.0, gi=spec['outfit'] != 'none', phase=phase_of(spec))
    if spec.get('anim'):
        from .motion import stance as moving
        source = moving(spec['anim'], spec.get('frame', 0))
    else:
        source = STANCES[spec['stance']]
    st = shaped(source, B)
    S = Sculpt()
    torso(S, st, B)
    for i in (0, 1):
        if not spec.get('graft_arms'):
            arm(S, st, i, B, spec['arms'], spec['hands'], gloves=spec['gloves'] == 'boxing', wrapped=spec['gloves'] == 'wraps')
        if not spec.get('graft_legs'):
            leg(S, st, i, B, spec['legs'], spec['hands'])
    if spec.get('graft_legs'):                                        # Chimera side test
        from .graft import legs as graft
        graft(S, st, spec['graft_legs'])
    if spec.get('graft_arms'):
        from .graft import scythes
        st.setdefault('worn', {})
        for i, side in ((0, -1), (1, 1)):                          # effects hang where the forearms were
            st['worn'][i] = (np.array(st['arms'][i][1]) * (side, 1, 1), np.array(st['arms'][i][2]) * (side, 1, 1), 1.0, 1.0)
        scythes(S, st, *spec['graft_arms'])
    if spec['arm_count'] == 'four':
        if spec.get('anim'):
            from .motion import stance as moving, ANIMS
            other = shaped(moving(spec['anim'], spec.get('frame', 0) + ANIMS[spec['anim']][0] // 2), B)
        else:
            other = shaped(STANCES['guard' if spec['stance'] == 'rest' else 'rest'], B)
        drop = V(0, st['chest'][1] - other['chest'][1] - 15, st['chest'][2] - other['chest'][2] - 3)
        for i in (0, 1):
            arm(S, other, i, B, spec['arms'], spec['hands'], grp_pair=(TORSO + 14 + i, TORSO + 16 + i), shift=drop, gloves=spec['gloves'] == 'boxing', wrapped=spec['gloves'] == 'wraps')
    h = Head(st)
    h.name, h.reach = spec['head'], MUZZLE_REACH.get(spec['head'], 0.0)
    skull(S, h)
    for f in HEADS[spec['head']]:
        f(S, h)
    for layer, choices in HEAD_LAYERS.items():
        f = choices[spec[layer]]
        if f:
            f(S, h)
    for layer, choices in {**BODY_LAYERS, **ACCESSORIES}.items():
        f = choices[spec[layer]]
        if f:
            f(S, st, B)
    drips(S, st, spec)
    veils = effects(S, st, B, spec)
    return dict(veils=veils, prims=S.prims, owner=S.owner, head=h.F, head_scale=h.SCALE, stance=st, heads=HEADS[spec['head']])
