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
def torso(S, st):
    pel, belly, chest, hump = (V(*st[k]) for k in ('pelvis', 'belly', 'chest', 'hump'))
    S.ball('fur', TORSO, chest, (23, 19, 17), amp=1.0)
    S.ball('fur', TORSO, hump, (19, 12, 13), blend=7, amp=1.0)
    S.ball('fur', TORSO, belly, (16, 15, 14), blend=8, amp=1.0)
    S.ball('fur', TORSO, pel, (15, 12, 13), blend=8, amp=1.0)
    for x in (-1, 1):
        S.ball('fur', TORSO, hump + V(x * 11, -3, -3), (10, 9, 9), blend=4, amp=1.0)          # shoulder blades
        S.ball('skin', TORSO, chest + V(x * 7.4, -1, 14.2), (8.4, 6.6, 3.8), blend=1.6)      # pectorals


def arm(S, st, i):
    side = -1 if i == 0 else 1
    grp, hgrp = (ARM_R, HAND_R) if i == 0 else (ARM_L, HAND_L)
    m = V(side, 1, 1)
    sh, el, wr, aim, grip = st['arms'][i]
    sh, el, wr, aim = V(*sh) * m, V(*el) * m, V(*wr) * m, unit(V(*aim) * m)
    out = unit(V(side, .15, -.4))
    S.cone('fur', grp, sh, el, 9.6, 7.0, amp=1.0)
    S.ball('fur', TORSO, sh + V(side * .5, 0, -1), (11.5, 11, 11), blend=7, amp=1.0)            # deltoid
    S.ball('fur', grp, sh + (el - sh) * .52 + V(0, 0, 2.5), (8.4, 9, 8.4), blend=4, amp=1.0)  # biceps
    S.cone('fur', grp, el, el + (wr - el) * .45, 7.4, 9.4, blend=2.5, amp=1.1)                 # ape forearm swells below the elbow
    S.cone('fur', grp, el + (wr - el) * .45, wr, 9.4, 5.8, blend=3, amp=1.1)
    for t, ln, r in ((.02, 11, 4.2), (.22, 10, 3.8), (.44, 9, 3.4), (.64, 7, 2.8)):            # hanging elbow fringe
        root = el + (wr - el) * t + out * 4.5
        S.cone('fur', grp, root, root + out * ln * .55 + V(0, -ln * .65, -ln * .25), r, .5, blend=1.2, amp=.5)
    hand(S, hgrp, wr, aim, grip, side)


def hand(S, grp, wr, aim, grip, side):
    across = unit(np.cross(aim, V(0, 0, 1) if abs(aim[2]) < .8 else V(0, 1, 0))) * side
    normal = unit(np.cross(across, aim)) * side
    if grip == 'knuckle' and normal[2] < 0:
        normal = -normal
    palm = wr + aim * 4.2
    S.cone('skin', grp, wr, palm, 5.0, 5.6)
    S.ball('skin', grp, palm, (6.0, 5.2, 5.4), blend=2)
    for n, k in enumerate((-1.5, -.5, .5, 1.5)):
        mat = f'finger{n}'
        base = palm + across * k * 3.15 + aim * 3.2
        if grip == 'palm':                                  # open: straight fingers with a little curl
            mid = base + aim * 4.6 + normal * .2
            tip = mid + aim * 3.6 + normal * 1.1
        elif grip == 'knuckle':                             # rolled under, weight on the middle joints
            mid = base + aim * 2.6 + normal * 1.6
            tip = mid + V(0, -.4, -4.0)
        else:                                               # closed fist
            mid = base + aim * 3.0 + normal * 1.2
            tip = mid - aim * 2.8 + normal * 2.2
        S.cone(mat, grp, base, mid, 2.0, 1.85, blend=.4)
        S.cone(mat, grp, mid, tip, 1.85, 1.45, blend=.4)
        S.ball('nail', grp, tip + unit(tip - mid) * .7 - normal * .7, (1.15, 1.15, 1.15))
    t0 = palm - across * 5.2 - aim * 1.0
    t1 = t0 - across * 1.6 + aim * 3.6 + normal * 1.6
    t2 = t1 + aim * 2.6 + normal * 1.2 + (across * 2.6 if grip != 'palm' else 0)
    S.cone('skin', grp, t0, t1, 2.7, 2.2, blend=1.4)
    S.cone('skin', grp, t1, t2, 2.2, 1.6, blend=.4)
    S.cone('fur', grp, wr - aim * 2, wr + aim * 1.6 - normal * .6, 6.4, 5.2, amp=.8)             # fur cuff over the wrist


def leg(S, st, i):
    side = -1 if i == 0 else 1
    grp, fgrp = (LEG_R, FOOT_R) if i == 0 else (LEG_L, FOOT_L)
    m = V(side, 1, 1)
    hip, knee, ankle, toe = st['legs'][i]
    hip, knee, ankle = V(*hip) * m, V(*knee) * m, V(*ankle) * m
    S.cone('fur', grp, hip, knee, 10.5, 7.4, amp=1.0)
    S.ball('fur', grp, hip + (knee - hip) * .3, (10.5, 10.5, 11), blend=5, amp=1.0)
    S.cone('fur', grp, knee, ankle, 7.6, 5.4, blend=2.5, amp=1.0)
    S.ball('fur', grp, knee + (ankle - knee) * .32 + V(0, 0, -2.6), (6.4, 7, 6.4), blend=3, amp=1.0)
    for t, ln in ((.45, 7), (.7, 8)):
        root = knee + (ankle - knee) * t + V(side * 3.5, 0, -2)
        S.cone('fur', grp, root, root + V(side * 2, -ln, -2), 3.2, .5, blend=1.2, amp=.5)
    fwd = unit(V(side * np.sin(np.radians(toe)), 0, np.cos(np.radians(toe))))
    across = np.cross(V(0, 1, 0), fwd) * side
    heel = V(ankle[0], 3.6, ankle[2])
    ball = heel + fwd * 10
    S.cone('skin', fgrp, ankle + V(0, -1, 0), heel, 4.6, 4.4)
    S.cone('skin', fgrp, heel, ball, 4.6, 3.6, blend=2)
    for k in (-.9, .1, 1.1, 2.0):
        base = ball + across * (k - .2) * 2.7
        tip = base + fwd * (6.2 - abs(k - .4) * .9) + V(0, -1.0, 0)
        S.cone(f'finger{int(k + 1)}', fgrp, base, tip, 1.75, 1.45, blend=.4)
        S.ball('nail', fgrp, tip + fwd * .7 + V(0, .7, 0), (1.0, 1.0, 1.0))
    t0 = heel + fwd * 4 - across * 3.6
    t1 = t0 + fwd * 4.6 - across * 3.8 + V(0, -.8, 0)
    S.cone('skin', fgrp, t0, t1, 2.7, 1.9, blend=1.2)
    S.ball('nail', fgrp, t1 + unit(t1 - t0) * .9 + V(0, .8, 0), (1.1, 1.0, 1.1))
    S.cone('fur', fgrp, ankle + V(0, 2.5, 0), ankle + V(0, -1.8, 0) + fwd, 5.8, 5.0, amp=.8)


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


def head(S, st):
    h = Head(st)
    b, c = h.ball, h.cone
    b(S, 'fur', HEAD, (0, 2.5, -3), (12.5, 12, 11.5), amp=.8, local_flow=BACK)
    b(S, 'fur', HEAD, (0, 11, -3), (5.5, 7.5, 8), blend=4, amp=.8, local_flow=BACK)            # sagittal crown
    b(S, 'fur', HEAD, (0, -4, -5), (11, 10, 9), blend=4, amp=.8, local_flow=BACK)              # thick nape
    for x in (-1, 1):
        for root, tip, r in (((8.5, -3, 0), (15.5, -10, -3), 3.8), ((8, -8, 1), (12, -17, -1), 3.4), ((10, 2, -3), (16, -2, -9), 3.2)):
            c(S, 'fur', HEAD, (x * root[0], root[1], root[2]), (x * tip[0], tip[1], tip[2]), r, .4, blend=2, amp=.4)   # cheek ruff
        # ears: rim and hollow
        b(S, 'skin', HEAD, (x * 12.8, .5, -3.5), (2.6, 4.3, 3.1))
        b(S, 'hollow', HEAD, (x * 14.4, .3, -2.6), (1.0, 2.4, 1.6))
    # bare face: a mask around deep-set eyes
    for x in (-1, 1):
        b(S, 'face', FACE, (x * 4.6, .2, 5.2), (5.4, 5.6, 4.6), blend=2)
        b(S, 'face', FACE, (x * 7.2, -3.6, 5.6), (3.6, 3.8, 4.0), blend=2)                    # cheekbone
    b(S, 'face', FACE, (0, 0, 7), (3.2, 5, 4), blend=1.5)                                      # nose bridge
    for x in (-1, 1):                                                                          # heavy brow shelf
        c(S, 'face', FACE, (x * 9.2, 3.4, 7.2), (x * 4.4, 5.4, 10.4), 1.9, 2.5, blend=1.2)
        c(S, 'face', FACE, (x * 4.4, 5.4, 10.4), (0, 4.0, 10.8), 2.5, 2.1, blend=1.2)
        c(S, 'face', FACE, (x * 7, -1.6, 9.6), (x * 2.2, -1.5, 10.6), 1.0, 1.0, blend=.8)      # lower lid fold
    # muzzle, nose and jaw
    b(S, 'face', FACE, (0, -6.8, 8.8), (8.2, 5.4, 6.6), blend=2)
    b(S, 'face', FACE, (0, -3.2, 12.6), (4.8, 2.9, 3.4), blend=1.4)                            # broad flat nose
    for x in (-1, 1):
        b(S, 'face', FACE, (x * 2.7, -3.7, 13.6), (2.3, 1.9, 2.3), blend=.8)                  # nostril wings
    b(S, 'face', FACE, (0, -11.3, 7.6), (6.6, 3.3, 6.0), blend=1.0)                            # lower jaw
    for x in (-1, 1):
        b(S, 'eye', EYES, (x * EYE_AT[0], EYE_AT[1], EYE_AT[2]), tuple(EYE_R))
    for x, y, z, r in ((-4, 13, 0, 2.8), (0, 16, -2, 3.2), (4, 13, -1, 2.6)):                   # crown locks
        c(S, 'fur', HEAD, (x * .7, y - 6, z + 1), (x, y + 2, z - 8), r, .4, blend=1.5, amp=.4)
    return h


def build(stance='rest'):
    st = STANCES[stance]
    S = Sculpt()
    torso(S, st)
    for i in (0, 1):
        arm(S, st, i)
        leg(S, st, i)
    h = head(S, st)
    return dict(prims=S.prims, owner=S.owner, head=h.F, head_scale=h.SCALE)
