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


def arm(S, st, i, B, style='gorilla', hands='knuckled', grp_pair=None, shift=None, gloves=False):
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
    if gloves:
        glove(S, hgrp, wr, aim, side)
    else:
        hand(S, hgrp, wr, aim, grip, side, hands)


def glove(S, grp, wr, aim, side):
    across = unit(np.cross(aim, V(0, 0, 1) if abs(aim[2]) < .8 else V(0, 1, 0))) * side
    mid = wr + aim * 7.5
    if mid[1] < 8.5:
        mid = V(mid[0], 8.5, mid[2])
    S.ball('glove', grp, mid, (8.6, 8.6, 8.6))
    S.ball('glove', grp, mid + aim * 3.5, (7.8, 7.8, 7.8), blend=3)
    thumb = mid - across * 7.2 - aim * 1.0
    S.cone('glove', grp + 20, thumb - aim * 2.5, thumb + aim * 4.5, 3.6, 3.2)
    S.cone('cuff', grp + 22, wr - aim * 2.5, wr + aim * 2.0, 6.6, 6.6)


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
    heel = V(ankle[0], 3.6, ankle[2])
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
}


class Head:
    SCALE = 1.08

    def __init__(self, st):
        self.F = Frame(rx(st['lean'] * .5), V(*st['head']))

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


# ---------------------------------------------------------------- supernatural
def horns_curved(S, h):
    for x in (-1, 1):
        pts = ((6, 9, 0), (15, 15, -2), (17, 25, 0), (12, 32, 4))
        for (a, b), r in zip(zip(pts, pts[1:]), ((3.6, 2.7), (2.7, 1.7), (1.7, .3))):
            h.cone(S, 'horn', HEAD, (x * a[0], a[1], a[2]), (x * b[0], b[1], b[2]), *r, blend=.4)


def horns_crown(S, h):
    for x, z, y in ((-8, 3, 22), (0, 7, 29), (8, 3, 22)):
        h.cone(S, 'horn', HEAD, (x * .85, 9, z), (x * 1.2, y, z - 1), 3.4, .3, blend=.3)


def flame_mane(S, st, B):
    chest = V(*st['hump'])
    for i, x in enumerate((-1, -.66, -.33, 0, .33, .66, 1)):
        root = chest + V(x * 21, 7 - 4 * abs(x), -7)
        tall = 26 if i % 2 else 18
        S.cone('flame', TORSO, root, root + V(x * 7, tall * .6, -8), 4.6, 2.6, blend=1.0)
        S.cone('flame', TORSO, root + V(x * 7, tall * .6, -8), root + V(x * 4, tall, -6), 2.6, .25, blend=1.0)


def stone_growth(S, st, B):
    c = V(*st['hump'])
    for x, y, z, r in ((-17, 9, -4, 7), (-10, 13, -8, 5), (-23, 3, -6, 5), (14, 11, -8, 4.5)):
        q = c + V(x, y, z)
        S.ball('growth', TORSO, q, (r, r * .8, r))
        S.cone('growth', TORSO, q, q + V(-1.5, r * 1.8, -1.5), r * .65, .4)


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


# a head is a face shape; ears, hair, whiskers and horns are their own choices
HEADS = {
    'gorilla': (muzzle_broad, cheeks_ruff),
    'orangutan': (muzzle_short, cheeks_pads),
    'chimpanzee': (muzzle_short,),
    'mandrill': (muzzle_long, cheeks_ruff),
    'snub_nosed': (muzzle_snub, cheeks_ruff),
    'proboscis': (muzzle_proboscis, cheeks_ruff),
}
HEAD_LAYERS = {
    'ears': {'small': ears_small, 'big': ears_big, 'pointed': ears_pointed},
    'hair': {'crest': crown_sagittal, 'smooth': None, 'spikes': crown_tuft, 'mohawk': crown_mohawk},
    'beard': {'none': None, 'long': beard_long},
    'moustache': {'none': None, 'long': moustache},
    'brows': {'none': None, 'long': brows_long},
    'horns': {'none': None, 'curved': horns_curved, 'crown': horns_crown},
    'headwear': {'none': None, 'headband': headband, 'circlet': circlet},
}
BODY_LAYERS = {
    'tail': {'none': None, 'long': tail_long, 'stub': tail_stub},
    'aura': {'none': None, 'flame_mane': flame_mane},
    'growth': {'none': None, 'stone': stone_growth},
}
ACCESSORIES = {          # order matters: the gi is cut from what is already there
    'outfit': {'none': None, 'gi': gi},
    'neck': {'none': None, 'beads': beads},
    'waist': {'none': None, 'sash': sash},
}
LAYERS = {
    'head': list(HEADS), 'eyes': ['amber', 'brown', 'pale', 'green', 'sapphire', 'ruby'], 'body': list(BODIES),
    'arms': list(ARMS), 'hands': list(HANDS), 'legs': list(LEGS),
    **{k: list(v) for k, v in {**HEAD_LAYERS, **BODY_LAYERS, **ACCESSORIES}.items()},
    'gloves': ['none', 'boxing'], 'saddle': ['none', 'silverback'], 'arm_count': ['two', 'four'], 'stance': list(STANCES),
}
SUPERNATURAL = {'horns': {'curved', 'crown'}, 'eyes': {'sapphire', 'ruby'}, 'aura': {'flame_mane'}, 'growth': {'stone'},
                'arm_count': {'four'}}


def shaped(st, B):
    """Only the shoulder and hip width follow the trunk; limb lengths and poses do not change."""
    wide = lambda p, k: (p[0] * k, p[1], p[2])
    out = {k: st[k] for k in ('pelvis', 'belly', 'chest', 'hump', 'head', 'lean')}
    out['arms'] = [(wide(sh, B['chest'][0]), wide(el, 1 + (B['chest'][0] - 1) * .7), wr, aim, grip) for sh, el, wr, aim, grip in st['arms']]
    out['legs'] = [(wide(hip, B['hips'][0]), knee, ankle, toe) for hip, knee, ankle, toe in st['legs']]
    return out


def build(spec):
    B = dict(BODIES[spec['body']], shag=1.0, gi=spec['outfit'] == 'gi')
    st = shaped(STANCES[spec['stance']], B)
    S = Sculpt()
    torso(S, st, B)
    for i in (0, 1):
        arm(S, st, i, B, spec['arms'], spec['hands'], gloves=spec['gloves'] == 'boxing')
        leg(S, st, i, B, spec['legs'], spec['hands'])
    if spec['arm_count'] == 'four':
        other = shaped(STANCES['guard' if spec['stance'] == 'rest' else 'rest'], B)
        drop = V(0, st['chest'][1] - other['chest'][1] - 15, st['chest'][2] - other['chest'][2] - 3)
        for i in (0, 1):
            arm(S, other, i, B, spec['arms'], spec['hands'], grp_pair=(TORSO + 14 + i, TORSO + 16 + i), shift=drop, gloves=spec['gloves'] == 'boxing')
    h = Head(st)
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
    return dict(prims=S.prims, owner=S.owner, head=h.F, head_scale=h.SCALE, stance=st, heads=HEADS[spec['head']])
