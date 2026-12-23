"""Disciple sprite parts: one 3D skeleton, many interchangeable part layers.

Every part is a function (body, joints, ctx) -> list of Prims on one layer.
Rendering the same skeleton pose for every part means any hairstyle, robe or
sash fits any frame of any animation in any facing. See
/docs/disciple-sprites.md §3 for the layer stack.
"""
import math
import numpy as np
from sdf3d import E, S, C, B, K, rot_x

V = lambda *a: np.array(a, float)

# ---------------------------------------------------------------- body shapes
# hs = height scale, sw = shoulder half width, g = girth, hr = head radius,
# hip = hip half width, stoop = forward lean (deg), belly = extra belly
BASE_SHAPES = {
    'child':   dict(hs=0.64, sw=4.3, g=0.80, hr=6.0, hip=1.9, stoop=0, belly=0.0),
    'slim':    dict(hs=1.00, sw=5.3, g=0.84, hr=6.1, hip=2.1, stoop=0, belly=0.0),
    'average': dict(hs=1.00, sw=6.0, g=1.00, hr=6.3, hip=2.4, stoop=0, belly=0.0),
    'broad':   dict(hs=1.02, sw=7.1, g=1.12, hr=6.4, hip=2.6, stoop=0, belly=0.0),
    'heavy':   dict(hs=0.97, sw=6.5, g=1.30, hr=6.5, hip=2.8, stoop=0, belly=1.6),
    'elder':   dict(hs=0.92, sw=5.6, g=0.95, hr=6.2, hip=2.3, stoop=13, belly=0.3),
}


def body_shape(shape, build):
    b = dict(BASE_SHAPES[shape])
    b['name'] = f'{shape}_{build}'
    b['build'] = build
    if build == 'f':
        b['hs'] *= 0.95
        b['sw'] *= 0.86
        b['g'] *= 0.92
        b['hip'] *= 1.0
        b['hr'] *= 0.97
        b['belly'] *= 0.6
    return b



# ------------------------------------------------------------ attack poses
# Shared combat animations (combat view): every part layer follows the same
# skeleton, so any robe, hair, sword or hat fits every attack. Each frame is a
# keyframe: legs (thigh angle forward, knee bend), arms (shoulder angle
# forward: 0 hangs, 90 straight ahead, 180 overhead; elbow bend), torso lean
# (deg forward), and for sword attacks the blade angle (0 up, 90 ahead).
# Rendered facing right only; the game mirrors them for left.
_G = (35, 85)          # guard arm
_GC = (20, 110)        # chambered fist at the hip
_ST = dict(L=(28, 28), R=(-22, 4))           # front stance, left foot forward
_DEEP = dict(L=(48, 50), R=(-34, 0))         # deep lunge
_K = lambda **kw: {**_ST, "aL": _G, "aR": _GC, **kw}
ATTACKS = {
    # unarmed
    'punch': [_K(), _K(aR=(55, 45), lean=4), _K(aL=_GC, aR=(88, 0), lean=10),
              _K(aL=_GC, aR=(86, 4), lean=8), _K(aR=(40, 80))],
    'palm': [_K(aL=(22, 105), aR=(22, 105), lean=-4), _K(aL=(50, 50), aR=(50, 50)),
             dict(_DEEP, aL=(84, 6), aR=(84, 6), lean=14), dict(_DEEP, aL=(82, 10), aR=(82, 10), lean=12),
             _K(aL=(40, 70), aR=(40, 70))],
    'kick': [_K(), dict(L=(4, 8), R=(62, 95), aL=_G, aR=_G, lean=-4),
             dict(L=(2, 6), R=(88, 4), aL=(60, 60), aR=(10, 30), lean=-12),
             dict(L=(2, 6), R=(80, 18), aL=(55, 65), aR=(15, 40), lean=-10),
             dict(L=(4, 8), R=(40, 70), aL=_G, aR=_G, lean=-2)],
    'sweep': [_K(), dict(L=(40, 70), R=(10, 40), aL=(50, 40), aR=_G, lean=10),
              dict(L=(62, 120), R=(78, 0), aL=(70, 10), aR=(30, 60), lean=22),
              dict(L=(62, 120), R=(70, 4), aL=(65, 15), aR=(30, 60), lean=20),
              dict(L=(30, 45), R=(-5, 15), aL=_G, aR=_G, lean=6)],
    'rising': [dict(L=(36, 52), R=(-18, 20), aL=_G, aR=(10, 40), lean=10),
               dict(L=(30, 38), R=(-18, 10), aL=_G, aR=(70, 60), lean=4),
               dict(L=(20, 20), R=(-20, 0), aL=_GC, aR=(150, 20), lean=-6),
               dict(L=(20, 20), R=(-20, 0), aL=_GC, aR=(160, 10), lean=-8),
               _K(aR=(50, 70))],
    # sword
    'slash': [_K(aR=(150, 30), blade=-40, lean=-6), _K(aR=(135, 0), blade=20, lean=-2),
              dict(_DEEP, aL=_GC, aR=(80, 0), blade=105, lean=12),
              dict(_DEEP, aL=_GC, aR=(50, 0), blade=140, lean=14),
              _K(aR=(40, 60), blade=40)],
    'thrust': [_K(aR=(25, 75), blade=90), _K(aR=(45, 40), blade=90, lean=4),
               dict(_DEEP, aL=(-20, 30), aR=(90, 0), blade=90, lean=16),
               dict(_DEEP, aL=(-20, 30), aR=(88, 2), blade=92, lean=15),
               _K(aR=(40, 55), blade=60)],
    'rising_cut': [dict(_DEEP, aL=_G, aR=(15, 10), blade=150, lean=12),
                   _K(aR=(60, 0), blade=95, lean=6),
                   _K(aL=_GC, aR=(125, 0), blade=25, lean=-4),
                   _K(aL=_GC, aR=(150, 10), blade=-10, lean=-8),
                   _K(aR=(45, 60), blade=40)],
}
# ready stance with a sword: one leg back, both hands on the hilt, blade tilted up (a slow breath)
ATTACKS['guard'] = [dict(L=(44, 58), R=(-38, 4), aL=(50, 58), aR=(50, 58), blade=b, lean=l)
                    for b, l in [(42, 7), (43, 7.5), (44, 8), (43, 7.5), (42, 7)]]
# Training-yard stances (the Elders' drills) and the unarmed fighting guard. Each is a held
# pose with a small drill in it, 5 frames; rendered facing down, right and up.
_HORSE = dict(L=(80, 88), R=(80, 88), sL=(14, 6), turn=58, lean=4)
_BOW = dict(L=(66, 72), R=(-52, 0), sL=(8, 0), sR=(8, 0), lean=10)
_EMPTY = dict(L=(55, 15), R=(40, 96), sL=(2, 0), sR=(10, 4), turn=0, lean=-2)
ATTACKS['horse'] = [dict(_HORSE, aL=_GC, aR=_GC), dict(_HORSE, aL=_GC, aR=(88, 0)),
                    dict(_HORSE, aL=_GC, aR=_GC), dict(_HORSE, aL=(88, 0), aR=_GC),
                    dict(_HORSE, aL=_GC, aR=_GC)]
ATTACKS['bow'] = [dict(_BOW, aL=(70, 40), aR=_GC), dict(_BOW, aL=_GC, aR=(90, 0), lean=12),
                  dict(_BOW, aL=_GC, aR=(90, 0), lean=12), dict(_BOW, aL=(70, 40), aR=_GC),
                  dict(_BOW, aL=(85, 10), aR=_GC, lean=10)]
ATTACKS['empty'] = [dict(_EMPTY, aL=(62, 40), aR=(30, 100)), dict(_EMPTY, aL=(66, 34), aR=(32, 98)),
                    dict(_EMPTY, aL=(70, 30), aR=(34, 96), lean=3), dict(_EMPTY, aL=(66, 34), aR=(32, 98)),
                    dict(_EMPTY, aL=(62, 40), aR=(30, 100))]
# bare-handed guard between blows: lead hand out, rear fist by the chin, a light bounce
ATTACKS['fist_guard'] = [dict(L=(30, 40), R=(-28, 12), aL=(72, 48), aR=(46, 108), lean=6 + d)
                         for d in (0, 0.8, 1.5, 0.8, 0)]
# Contextual kung fu (docs/kungfu.md): battle-view poses only (build_battle.py). A technique is
# drawn from its pieces: its stance's held pose, then its strike's. Extra keys: air (feet leave
# the ground, sprite px), tilt (deg, sideways lean), oL/oR (deg, arm swung out to its own side).
def _hold(a, b):
    return [a, a, b, b, a]


_LOW = dict(L=(78, 92), R=(-30, 40))
_ONE = dict(L=(2, 4), R=(78, 112))
_SIT = dict(L=(88, 84), R=(76, 96))
ATTACKS.update({
    # --- stances, armed or not
    'st_horse': _hold(dict(_HORSE, aL=(62, 62), aR=(28, 100), blade=10), dict(_HORSE, aL=(66, 56), aR=(28, 100), blade=14, lean=6)),
    'st_crane': _hold(dict(_ONE, aL=(10, 22), aR=(14, 26), oL=100, oR=112, blade=-24, lean=-2),
                      dict(_ONE, aL=(12, 14), aR=(16, 18), oL=112, oR=122, blade=-32, lean=-3)),
    'st_tiger': _hold(dict(_LOW, aL=(74, 40), aR=(58, 70), oL=26, oR=26, blade=70, lean=24),
                      dict(_LOW, aL=(80, 34), aR=(54, 76), oL=26, oR=26, blade=74, lean=28)),
    'st_snake': _hold(dict(L=(56, 104), R=(-8, 62), aL=(96, 26), aR=(36, 112), blade=84, lean=12),
                      dict(L=(56, 104), R=(-8, 62), aL=(106, 8), aR=(36, 112), blade=90, lean=8)),
    'st_mantis': _hold(dict(L=(48, 20), R=(28, 82), aL=(96, 72), aR=(80, 96), blade=40, lean=2),
                       dict(L=(48, 20), R=(28, 82), aL=(90, 84), aR=(86, 88), blade=44, lean=4)),
    'st_drunk': _hold(dict(L=(26, 30), R=(-6, 26), aL=(84, 70), aR=(46, 60), oR=40, blade=120, lean=-12, tilt=15),
                      dict(L=(8, 30), R=(14, 20), aL=(70, 86), aR=(56, 40), oR=30, blade=100, lean=8, tilt=-16)),
    'st_immortal': _hold(dict(L=(58, 14), R=(34, 92), aL=(86, 4), aR=(158, 18), blade=78, lean=-4),
                         dict(L=(58, 14), R=(34, 92), aL=(88, 0), aR=(162, 14), blade=82, lean=-2)),
    # --- strikes, bare-handed
    'spin_kick': [_K(tilt=8), dict(L=(14, 40), R=(30, 90), aL=(80, 60), aR=(20, 40), oL=50, oR=50, lean=6, air=3),
                  dict(L=(30, 100), R=(96, 4), sR=(22, 16), aL=(60, 30), aR=(40, 20), oL=70, oR=70, lean=-16, air=9),
                  dict(L=(20, 80), R=(84, 14), sR=(30, 20), aL=(60, 40), aR=(40, 30), oL=60, oR=60, lean=-12, air=6), _K()],
    'fly_kick': [dict(L=(70, 100), R=(20, 70), aL=_GC, aR=_GC, lean=16), dict(L=(60, 110), R=(20, 90), aL=(60, 60), aR=(40, 80), lean=4, air=8),
                 dict(L=(46, 124), R=(92, 0), aL=(70, 60), aR=(-30, 20), lean=-20, air=13),
                 dict(L=(46, 120), R=(90, 2), aL=(70, 60), aR=(-30, 20), lean=-20, air=9), _K(lean=6)],
    'flurry': [_K(aL=(88, 0), aR=_GC, lean=8), _K(aL=_GC, aR=(96, 0), lean=10), _K(aL=(74, 6), aR=_GC, lean=10),
               _K(aL=_GC, aR=(88, 0), lean=12), _K(aL=(60, 40), aR=(60, 60))],
    'point': [_K(aR=(70, 110), lean=-4), _K(aR=(80, 70), aL=_GC), dict(_DEEP, aL=(-30, 20), aR=(98, 0), lean=12),
              dict(_DEEP, aL=(-30, 20), aR=(96, 2), lean=12), _K()],
    'elbow': [_K(aR=(40, 120), lean=-6), dict(_BOW, aL=(80, 60), aR=(70, 130), lean=6), dict(_DEEP, aL=(70, 80), aR=(98, 142), lean=22),
              dict(_DEEP, aL=(70, 80), aR=(92, 142), lean=20), _K()],
    'claw': [_K(aL=(130, 30), aR=(140, 40), oR=20, lean=-8), _K(aL=(110, 30), aR=(120, 20), oR=16),
             dict(_LOW, aL=(70, 20), aR=(76, 6), lean=28), dict(_LOW, aL=(40, 40), aR=(36, 20), lean=30), _K(lean=8)],
    # --- strikes with a blade
    'low_cut': [_K(aR=(60, 60), blade=40, lean=6), dict(L=(70, 118), R=(20, 70), aL=_G, aR=(60, 20), blade=100, lean=20),
                dict(L=(76, 124), R=(10, 76), aL=(30, 60), aR=(46, 0), blade=112, lean=28),
                dict(L=(76, 124), R=(10, 76), aL=(30, 60), aR=(20, 0), oR=20, blade=122, lean=26), _K(aR=(40, 60), blade=50)],
    'leap_cut': [dict(L=(70, 100), R=(20, 70), aL=_G, aR=(100, 60), blade=0, lean=16),
                 dict(L=(56, 110), R=(10, 90), aL=(80, 60), aR=(165, 20), blade=-50, lean=-10, air=11),
                 dict(L=(60, 90), R=(-10, 70), aL=(60, 60), aR=(110, 0), blade=80, lean=16, air=9),
                 dict(_DEEP, aL=_GC, aR=(60, 0), blade=130, lean=24), _K(aR=(40, 60), blade=50)],
    'flick': [_K(aR=(60, 80), blade=80), _K(aR=(80, 30), blade=100, lean=6), dict(_DEEP, aL=(20, 100), aR=(92, 0), blade=70, lean=8),
              dict(_DEEP, aL=(20, 100), aR=(104, 0), blade=36, lean=4), _K(aR=(50, 60), blade=40)],
    # --- answers and mishaps
    'sway': [_K(lean=-6), _K(aL=(60, 40), aR=(-10, 30), lean=-30), _K(aL=(66, 30), aR=(-24, 20), lean=-46),
             _K(aL=(66, 30), aR=(-24, 20), lean=-46), _K(lean=-10)],
    'duck': [_K(blade=60), dict(_LOW, aL=(80, 90), aR=(40, 100), lean=30, blade=80), dict(L=(98, 130), R=(30, 118), aL=(90, 90), aR=(30, 100), lean=40, blade=90),
             dict(L=(98, 130), R=(30, 118), aL=(90, 90), aR=(30, 100), lean=40, blade=90), _K(blade=60)],
    'hop': [dict(L=(70, 100), R=(30, 80), aL=_G, aR=_G, lean=14, blade=60), dict(L=(80, 120), R=(60, 120), aL=(80, 40), aR=(70, 40), oL=40, oR=40, lean=6, air=10, blade=40),
            dict(L=(88, 128), R=(76, 128), aL=(90, 30), aR=(80, 30), oL=60, oR=60, lean=6, air=15, blade=30),
            dict(L=(60, 90), R=(40, 90), aL=(80, 30), aR=(70, 30), oL=50, oR=50, lean=6, air=8, blade=40), _K(blade=60)],
    'parry': [_K(blade=40), _K(aL=(100, 80), aR=(104, 70), blade=20, lean=-4), _K(aL=(112, 70), aR=(118, 60), blade=8, lean=-8),
              _K(aL=(112, 70), aR=(118, 60), blade=8, lean=-8), _K(blade=40)],
    'catch': [_K(), _K(aL=(100, 50), aR=(100, 50), oL=30, oR=30), dict(_BOW, aL=(108, 26), aR=(108, 26), lean=-4),
              dict(_BOW, aL=(108, 26), aR=(108, 26), lean=-4), _K()],
    'fling': [_K(aR=(-30, 40), lean=-6, blade=60), dict(_LOW, aL=_G, aR=(10, 10), lean=26, blade=100), dict(_BOW, aL=_GC, aR=(110, 0), lean=8, blade=60),
              dict(_BOW, aL=_GC, aR=(120, 6), lean=4, blade=50), _K(blade=40)],
    'stagger': _hold(dict(L=(30, 30), R=(-30, 40), aL=(10, 20), aR=(-10, 30), oL=95, oR=70, lean=-24, tilt=12, blade=130),
                     dict(L=(16, 40), R=(-22, 50), aL=(20, 30), aR=(6, 40), oL=70, oR=95, lean=-14, tilt=-10, blade=140)),
    'kneel': _hold(dict(L=(88, 88), R=(4, 92), aL=(56, 20), aR=(40, 10), lean=26, blade=170), dict(L=(88, 88), R=(4, 92), aL=(52, 24), aR=(38, 12), lean=32, blade=170)),
    'sit': _hold(dict(_SIT, aL=(-40, 10), aR=(-46, 6), oL=20, oR=20, lean=-26, blade=100), dict(_SIT, aL=(-36, 10), aR=(-42, 6), oL=20, oR=20, lean=-18, blade=100)),
    'salute': _hold(dict(L=(4, 4), R=(-4, 4), aL=(72, 72), aR=(72, 72), lean=4, blade=170), dict(L=(4, 4), R=(-4, 4), aL=(76, 66), aR=(76, 66), lean=20, blade=170)),
})
BATTLE_STANCES = ['st_horse', 'st_crane', 'st_tiger', 'st_snake', 'st_mantis', 'st_drunk', 'st_immortal']
BATTLE_BARE = ['palm', 'sweep', 'rising', 'spin_kick', 'fly_kick', 'flurry', 'point', 'elbow', 'claw']
BATTLE_BLADE = ['rising_cut', 'low_cut', 'leap_cut', 'flick']
BATTLE_ANSWERS = ['sway', 'duck', 'hop', 'parry', 'catch', 'fling', 'stagger', 'kneel', 'sit', 'salute']
UNARMED_ATTACKS = ['punch', 'palm', 'kick', 'sweep', 'rising']
SWORD_ATTACKS = ['slash', 'thrust', 'rising_cut']
STANCES = ['guard']
TRAINING = ['horse', 'bow', 'empty', 'fist_guard']   # rendered for down, right and up

# ------------------------------------------------------------------- skeleton

def _turn(d, sx, deg):
    """Turn a leg direction out about the vertical axis (knees out over the toes)."""
    if not deg:
        return d
    r = math.radians(deg)
    return V(d[0] * math.cos(r) + sx * d[2] * math.sin(r), d[1], d[2] * math.cos(r) - sx * d[0] * math.sin(r))


def _abduct(d, sx, deg):
    """Swing a leg direction out to its own side by deg (rotation about the forward axis)."""
    if not deg:
        return d
    r = math.radians(deg)
    return V(d[0] * math.cos(r) + sx * (-d[1]) * math.sin(r), d[1] * math.cos(r), d[2])

def pose(body, anim, frame, nframes):
    """Returns joints dict (model space, y up, facing +z)."""
    hs = body['hs']
    thigh = shin = 7.5 * hs
    torso = 9.6 * hs
    upper = 6.4 * hs
    fore = 5.6 * hs
    p = 2 * math.pi * frame / nframes
    breathe = 0.0
    if anim == 'walk':
        g = 24 * math.sin(p)
        legs = {'L': (g, 42 * max(0, math.cos(p))), 'R': (-g, 42 * max(0, -math.cos(p)))}
        arms = {'L': (-20 * math.sin(p), 18 + 12 * max(0, -math.sin(p))),
                'R': (20 * math.sin(p), 18 + 12 * max(0, math.sin(p)))}
        sway = 0.6 * math.sin(p)
    elif anim == 'idle':
        legs = {'L': (0, 0), 'R': (0, 0)}
        breathe = 0.5 - 0.5 * math.cos(p)            # 0..1
        arms = {'L': (3 - 2 * breathe, 14), 'R': (3 - 2 * breathe, 14)}
        sway = 0.0
    elif anim in ATTACKS:
        k = ATTACKS[anim][frame % len(ATTACKS[anim])]
        legs = {'L': k['L'], 'R': k['R']}
        spread = {'L': k.get('sL', (0, 0)), 'R': k.get('sR', k.get('sL', (0, 0)))}
        turn = k.get('turn', 0)
        arms = {'L': k['aL'], 'R': k['aR']}
        sway = 0.0
    else:
        raise ValueError(anim)

    if anim not in ATTACKS:
        spread = {'L': (0, 0), 'R': (0, 0)}
        turn = 0
    J = {'anim': anim, 'phase': p, 'sway': sway, 'breathe': breathe}
    lean = 0.0
    if anim in ATTACKS:
        k = ATTACKS[anim][frame % len(ATTACKS[anim])]
        lean = k.get('lean', 0.0)
        if 'blade' in k:
            J['blade_ang'] = k['blade']
    extra = k if anim in ATTACKS else {}
    ankle_h = 1.9
    hipY = ankle_h + thigh + shin
    # legs (hip -> knee -> ankle), angle +forward (toward +z)
    for side, sx in (('L', 1), ('R', -1)):
        ga, ka = legs[side]
        st, ss = spread[side]     # sideways spread of thigh and shin (deg): a horse stance from the front
        hp = V(sx * body['hip'], hipY, 0)
        a = math.radians(ga)
        kn = hp + _turn(_abduct(V(0, -math.cos(a), math.sin(a)), sx, st), sx, turn) * thigh
        b = math.radians(ga - ka)
        an = kn + _turn(_abduct(V(0, -math.cos(b), math.sin(b)), sx, ss), sx, turn) * shin
        J['hip' + side], J['knee' + side], J['ankle' + side] = hp, kn, an
    # plant the lowest foot on the ground, snap bob to whole pixels
    low = min(J['ankleL'][1], J['ankleR'][1])
    bob = round(ankle_h - low) + extra.get('air', 0)
    for k in list(J):
        if isinstance(J[k], np.ndarray):
            J[k] = J[k] + V(0, bob, 0)
    hipY += bob
    pelvis = V(0, hipY + 1.0, 0)
    stoop = math.radians(body['stoop'] + lean)
    up = V(0, math.cos(stoop), math.sin(stoop))
    if extra.get('tilt'):
        tl = math.radians(extra['tilt'])
        up = V(math.sin(tl), up[1] * math.cos(tl), up[2])
    chest = pelvis + up * torso + V(0, breathe * 0.45, 0)
    J['pelvis'], J['chest'], J['up'] = pelvis, chest, up
    J['waist'] = pelvis + up * 2.0
    neck = chest + up * 2.2
    J['neck'] = neck
    J['head'] = neck + up * (body['hr'] * 1.0) + V(0, 0, body['stoop'] * 0.06)
    for side, sx in (('L', 1), ('R', -1)):
        aa, eb = arms[side]
        sh = chest + V(sx * body['sw'], -0.9, 0)
        a = math.radians(aa + body['stoop'] * 0.5)
        out = extra.get('o' + side, 0)       # arm swung out to its own side
        el = sh + _abduct(np.array([sx * 0.16, -math.cos(a), math.sin(a)]), sx, out) / 1.013 * upper
        b = math.radians(aa + eb + body['stoop'] * 0.5)
        wr = el + _abduct(np.array([sx * 0.05, -math.cos(b), math.sin(b)]), sx, out) * fore
        J['shoulder' + side], J['elbow' + side], J['wrist' + side] = sh, el, wr
        J['hand' + side] = wr + _abduct(np.array([0, -math.cos(b), math.sin(b)]), sx, out) * 1.1
    return J


# ---------------------------------------------------------------------- parts

HEAD_SHAPES = {   # x, y, z scale of the skull; jaw width, jaw drop, chin point
    'oval':   (1.00, 1.00, 1.00, 0.72, 0.50, 0.0),
    'round':  (1.06, 0.97, 1.00, 0.82, 0.44, 0.0),
    'square': (1.04, 1.00, 1.00, 0.88, 0.52, 0.0),
    'long':   (0.95, 1.07, 1.00, 0.68, 0.56, 0.0),
    'heart':  (1.04, 1.00, 1.00, 0.60, 0.55, 0.5),
}


def head_k(b):
    return HEAD_SHAPES[b.get('head', 'oval')]


def part_body(b, J):
    L = 'body'
    hr, g = b['hr'], b['g']
    hc = J['head']
    kx, ky, kz, jw, jd, cp = head_k(b)
    prims = [
        E(L, hc, V(hr * 0.93 * kx, hr * ky, hr * 0.95 * kz)),
        E(L, hc + V(0, -hr * jd, hr * 0.12), V(hr * jw, hr * 0.55, hr * 0.72), blend=1.2),
        E(L, hc + V(hr * 0.9 * kx, -0.4, -0.2), V(0.9, 1.5, 1.0), blend=0.3),
        E(L, hc + V(-hr * 0.9 * kx, -0.4, -0.2), V(0.9, 1.5, 1.0), blend=0.3),
        C(L, J['chest'] + J['up'] * 0.5, J['head'] - J['up'] * 3.0, 2.0 * g, 1.9, blend=0.8),
        C(L, J['pelvis'], J['chest'], 4.2 * g + b['belly'], 4.6 * g, zscale=1.3),
        C(L, J['shoulderL'], J['shoulderR'], 2.3 * g, blend=1.5),
    ]
    for s in 'LR':
        prims += [C(L, J['shoulder' + s], J['elbow' + s], 1.7 * g, 1.4 * g, blend=0.5),
                  C(L, J['elbow' + s], J['wrist' + s], 1.4 * g, 1.15, blend=0.4),
                  E(L, J['hand' + s], V(1.3, 1.5, 1.2), blend=0.5),
                  C(L, J['hip' + s], J['knee' + s], 2.3 * g, 1.8, blend=0.5),
                  C(L, J['knee' + s], J['ankle' + s], 1.8, 1.3, blend=0.4),
                  E(L, J['ankle' + s] + V(0, -0.8, 0.9), V(1.4, 1.0, 2.3), blend=0.4)]
    return prims


def part_legwear(b, J, kind='trousers'):
    L = 'legwear'
    g = b['g']
    prims = [C(L, J['pelvis'] + V(0, 0.5, 0), J['pelvis'] - V(0, 1.5, 0), 4.3 * g + b['belly'] * 0.5, 4.0 * g, zscale=1.3)]
    for s in 'LR':
        if kind == 'trousers':
            prims += [C(L, J['hip' + s], J['knee' + s], 2.7 * g, 2.3 * g, blend=0.8),
                      C(L, J['knee' + s], J['ankle' + s] + V(0, 0.4, 0), 2.3 * g, 2.1, blend=0.6)]
        else:  # wrapped shins: banded leggings
            def band(p, n, li):
                return li * (0.82 + 0.18 * (np.sin(p[:, 1] * 2.6) > 0))
            prims += [C(L, J['hip' + s], J['knee' + s], 2.6 * g, 2.1 * g, blend=0.8),
                      C(L, J['knee' + s], J['ankle' + s] + V(0, 0.2, 0), 2.0, 1.6, blend=0.5, shade=band)]
    return prims


def part_shoes(b, J, kind='cloth'):
    L = 'shoes'
    prims = []
    for s in 'LR':
        a = J['ankle' + s]
        k = J['knee' + s]
        lift = max(0.0, a[1] - 1.9 - J['pelvis'][1] + J['pelvis'][1])
        if kind == 'cloth':
            prims += [E(L, a + V(0, -0.85, 1.0), V(1.65, 1.15, 2.6)),
                      E(L, a + V(0, 0.1, 0.0), V(1.55, 1.0, 1.6), blend=0.6)]
        else:  # straw sandals: sole + straps
            def strap(p, n, li):
                return np.where(np.sin(p[:, 2] * 3.5) > 0.4, li * 0.75, li)
            prims += [E(L, a + V(0, -1.55, 1.0), V(1.7, 0.45, 2.7), shade=strap),
                      E(L, a + V(0, -0.85, 1.0), V(1.45, 0.75, 2.3), blend=0.3, shade=strap)]
    return prims


def _folds(axis_top, freq=7, amp=0.16, start=0.0):
    def f(p, n, li):
        q = p - axis_top
        ang = np.arctan2(q[:, 0], q[:, 2])
        depth = np.clip((-q[:, 1] - start) / 8.0, 0, 1)
        return li * (1 - amp * depth * (0.5 + 0.5 * np.sin(ang * freq + q[:, 1] * 0.25)))
    return f


def _collar(J, b, trim_slot=18):
    """Cross-collar (right over left) trim + neck band painted on the robe."""
    ch = J['chest']
    sw = b['sw']

    def f(p, n, li):
        q = p - ch
        v = q[:, 1]
        x = q[:, 0]
        front = q[:, 2] > 0.6
        out = li.copy()
        # main lapel: from neck (slightly to viewer's right) down to wearer's right under arm
        x1 = 1.4 - 0.78 * (0.8 - v) * (sw / 6.0)
        m1 = front & (np.abs(x - x1) < 0.75) & (v > -7.5 * b['hs']) & (v < 1.6)
        x2 = -1.5 + 0.75 * (0.8 - v)
        m2 = front & (np.abs(x - x2) < 0.7) & (v > -1.6) & (v < 1.6)
        neck = (v > 2.0) & (np.abs(x) < 2.8) & (q[:, 2] > -1.0)
        m = m1 | m2 | neck
        out[m] = trim_slot
        return out
    return f


ROBES = {
    # hem height above ground, sleeve end radius, trousers visible?
    'work_tunic': dict(hem=10.5, cuff=2.3, skirt_flare=1.0, long=False),
    'standard':   dict(hem=5.0, cuff=3.3, skirt_flare=1.6, long=False),
    'formal':     dict(hem=1.6, cuff=4.2, skirt_flare=2.4, long=True),
}


def part_robe(b, J, kind='standard'):
    L = 'robe'
    R = ROBES[kind]
    g, hs = b['g'], b['hs']
    shade_coll = _collar(J, b)
    prims = [
        C(L, J['pelvis'] - J['up'] * 0.5, J['chest'], (4.9 * g + b['belly']), 5.2 * g, zscale=1.3, shade=shade_coll),
        C(L, J['shoulderL'] + V(0, 0.3, 0), J['shoulderR'] + V(0, 0.3, 0), 2.75 * g, blend=1.6, shade=shade_coll),
    ]
    # skirt: hem follows the legs
    kz = (J['kneeL'][2] + J['kneeR'][2]) * 0.35
    az = (J['ankleL'][2] + J['ankleR'][2]) * 0.3
    spread = abs(J['ankleL'][2] - J['ankleR'][2])
    hem_y = R['hem'] * (0.75 + 0.25 * hs) + (J['pelvis'][1] - (1.9 + 15 * hs + 1))
    drop = (1.9 + 15 * hs + 1) - J['pelvis'][1]
    if drop > 4.0:   # a deep stance: the skirt is hitched up and gathered, knees show below it
        hem_y = max(hem_y, J['pelvis'][1] - 5.0 * hs - 0.5 * R['hem'] * hs)
    top = J['waist']
    wide = max(0.0, abs(J['kneeL'][0] - J['kneeR'][0]) - 2 * b['hip'])   # knees pushed out (horse stance)
    hem_r = 5.0 * g + b['belly'] * 0.6 + R['skirt_flare'] + spread * 0.12 + wide * 0.2
    hem_c = V(J['sway'] * 0.5, hem_y, kz * 0.5 + az * 0.5 + b['stoop'] * 0.05)
    prims.append(K(L, top, hem_c, 5.1 * g + b['belly'], hem_r, rr=0.8, zscale=1.25,
                   blend=1.0, shade=_folds(top, start=2.0)))
    # sleeves
    for s in 'LR':
        sh, el, wr = J['shoulder' + s], J['elbow' + s], J['wrist' + s]
        cuff_end = wr - (wr - el) / np.linalg.norm(wr - el) * 0.4
        prims += [C(L, sh, el, 2.4 * g, 2.5 * g, blend=0.4),
                  K(L, el - (wr - el) * 0.25, cuff_end, 2.5 * g, R['cuff'] * (0.9 + 0.1 * g), rr=0.7, blend=0.6)]
        if R['cuff'] > 3:   # hanging sleeve bag
            prims.append(E(L, cuff_end + V(0, -1.4, -0.8) - (wr - el) * 0.25, V(R['cuff'] * 0.6, R['cuff'] * 0.9, R['cuff'] * 0.55), blend=1.0))
    return prims


def part_sash(b, J, kind='knot'):
    L = 'sash'
    g = b['g']
    w = J['waist']
    r = 5.1 * g + b['belly'] + 0.45
    prims = [K(L, w - J['up'] * 1.0, w + J['up'] * 1.0, r, r, rr=0.5, zscale=1.3)]
    if kind in ('knot', 'tails'):
        fz = r / 1.3 + 0.2
        kn = w + V(-1.6, 0, fz)
        prims.append(E(L, kn, V(1.0, 0.9, 0.7)))
        if kind == 'tails' or True:
            prims += [K(L, kn + V(-0.3, -0.3, 0.1), kn + V(-0.7 - J['sway'], -4.6 * b['hs'], 0.6), 0.55, 0.65, rr=0.3),
                      K(L, kn + V(0.3, -0.3, 0.1), kn + V(0.5 - J['sway'], -3.6 * b['hs'], 0.7), 0.5, 0.6, rr=0.3)]
    return prims


# ------------------------------------------------------------------- hair

def _hair_cuts(b, J):
    hc, hr = J['head'], b['hr']
    return [
        # face window: rounded hairline that arches up at the temples
        E('x', hc + V(0, -2.6, 6.0), V(hr * 1.05, 4.4, 5.8)),
        B('x', hc + V(0, -5.5, 5.4), V(hr * 3, 4.6, 5.0), 0.8),
        # below cheekbones, in front of the ears
        B('x', hc + V(0, -9.2, 4.0), V(hr + 3, 6.0, 4.8)),
        # keep chest and shoulders clear
        B('x', hc + V(0, -16.0, 6.4), V(12, 10, 5.2)),
    ]


def _strands(hc, freq=9, amp=0.12, part=False):
    def f(p, n, li):
        q = p - hc
        ang = np.arctan2(q[:, 0], q[:, 2] + 2.0)
        out = li * (1 - amp * (0.5 + 0.5 * np.sin(ang * freq)))
        if part:   # centre parting line on the crown, front half
            out = np.where((np.abs(q[:, 0]) < 0.3) & (q[:, 2] > 0.5) & (q[:, 1] > 0), out * 0.6, out)
        return out
    return f


def hair_cap(b, J, L, extra=0.55):
    hc, hr = J['head'], b['hr']
    kx, ky, kz = head_k(b)[:3]
    cuts = _hair_cuts(b, J)
    return [E(L, hc + V(0, 0.55, -0.35), V(hr * 0.93 * kx + extra, hr * ky + extra - 0.1, hr * 0.95 + extra),
              cut=cuts, shade=_strands(hc, part=True))]


def part_hair(b, J, style):
    L = 'hair'
    hc, hr = J['head'], b['hr']
    up = J['up']
    cuts = _hair_cuts(b, J)
    sway = J['sway']
    br = J['breathe']
    TIE, PIN = 18, 19
    def fixed_slot(slot):
        return lambda p, n, li: np.full(len(li), float(slot))

    if style == 'shaved':
        prims = hair_cap(b, J, L, extra=0.12)
        # ordination dots (3 x 3) burned on the crown
        def dots(p, n, li):
            q = p - (hc + V(0, hr * 0.92, -0.5))
            ix = np.round(q[:, 0] / 1.3); iz = np.round(q[:, 2] / 1.3)
            m = (np.abs(ix) <= 1) & (np.abs(iz) <= 1) & (np.abs(q[:, 0] - ix * 1.3) < 0.35) & (np.abs(q[:, 2] - iz * 1.3) < 0.35) & (q[:, 1] > -1.0)
            return np.where(m, 18.0, li)
        prims[0].shade = dots
        return prims
    prims = hair_cap(b, J, L)
    if style == 'topknot':
        top = hc + up * (hr + 1.3) + V(0, 0, -0.9)
        prims += [S(L, top, 2.3, shade=_strands(top, 6)),
                  C(L, top - up * 1.6, top - up * 0.9, 1.6, 1.7, shade=fixed_slot(TIE)),
                  C(L, top + V(-3.1, 0.2, 0.2), top + V(3.1, 0.6, 0.2), 0.42, 0.42, shade=fixed_slot(PIN))]
    elif style == 'ponytail':
        tie = hc + V(0, hr * 0.62, -hr * 0.95)
        mid = tie + V(-sway * 0.9, -4.8, -2.6)
        end = mid + V(-sway * 1.6, -5.5 + br * 0.3, 0.6)
        prims += [S(L, tie, 1.35, shade=fixed_slot(TIE)),
                  C(L, tie + V(0, -0.4, -0.9), mid, 1.85, 1.6, blend=0.6, shade=_strands(tie, 5)),
                  C(L, mid, end, 1.6, 0.8, blend=0.8, shade=_strands(tie, 5))]
    elif style == 'long':
        bc = hc + V(0, 0.4, -2.2)
        prims += [C(L, bc, hc + V(-sway * 0.5, -10.5 * b['hs'] - 2, -3.4), hr * 0.98, hr * 0.78, zscale=1.55,
                    blend=1.0, cut=cuts, shade=_strands(hc, 11)),
                  C(L, hc + V(hr * 0.82, 0.5, 0.6), hc + V(hr * 0.88, -6.5, 0.4), 1.2, 1.0, blend=0.6, shade=_strands(hc, 11)),
                  C(L, hc + V(-hr * 0.82, 0.5, 0.6), hc + V(-hr * 0.88, -6.5, 0.4), 1.2, 1.0, blend=0.6, shade=_strands(hc, 11)),
                  C(L, hc + V(-1.8, hr * 0.62, hr * 0.62), hc + V(0.6, hr * 0.84, hr * 0.42), 0.55, shade=fixed_slot(TIE))]
    elif style == 'twin_buns':
        for sx in (1, -1):
            c = hc + V(sx * hr * 0.6, hr * 0.92, -0.7)
            prims += [S(L, c, 2.15, shade=_strands(c, 5)),
                      C(L, c + V(-sx * 0.6, -1.4, 0.2), c + V(-sx * 0.3, -0.8, 0.6), 1.2, 1.1, shade=fixed_slot(TIE))]
    elif style == 'braid':
        tie = hc + V(0, -hr * 0.55, -hr * 0.85)
        pts = [tie + V(-sway * k * 0.4, -k * 2.1, -0.4 * k) for k in range(6)]
        for i in range(5):
            def bshade(p, n, li, a=pts[i], bb=pts[i + 1]):
                t = (p[:, 1] - a[1]) / (bb[1] - a[1] + 1e-6)
                return li * (0.85 + 0.25 * np.abs(np.sin(t * math.pi)))
            prims.append(C(L, pts[i], pts[i + 1], 1.45 - i * 0.08, 1.35 - i * 0.08, blend=0.3, shade=bshade))
        prims.append(S(L, pts[-1] + V(0, -0.6, 0), 0.9, shade=fixed_slot(TIE)))
    elif style == 'cropped':
        prims = hair_cap(b, J, L, extra=0.85)
    return prims


HAIRSTYLES = ['topknot', 'ponytail', 'long', 'twin_buns', 'braid', 'cropped', 'shaved']


# --------------------------------------------------------------- face decals
# Sprite-scale faces (6-8 px). Each face is a set of pixel stamps anchored on
# the head surface. Slots refer to the skin palette row: 8 eye, 9 eye white,
# 10 lips, 11 blush, 12 brow.
FACES = {
    'plain':  dict(eye=[(0, 0, 8), (0, 1, 8)], brow=None, mouth=[(0, 0, 10)], blush=False, eye_dx=2.0),
    'bright': dict(eye=[(0, 0, 8), (0, 1, 8), (1, 0, 9)], brow=None, mouth=[(0, 0, 10)], blush=True, eye_dx=2.1),
    'narrow': dict(eye=[(0, 0, 8), (1, 0, 8)], brow=[(0, 0, 12), (1, 0, 12)], mouth=[(0, 0, 10), (1, 0, 10)], blush=False, eye_dx=2.2),
    'stern':  dict(eye=[(0, 0, 8), (0, 1, 8)], brow=[(-1, 0, 12), (0, 0, 12), (1, 1, 12)], mouth=[(0, 0, 10), (1, 0, 10)], blush=False, eye_dx=2.0),
    'soft':   dict(eye=[(0, 0, 8), (0, 1, 8)], brow=[(0, 0, 13)], mouth=[(0, 0, 10)], blush=True, eye_dx=2.3),
}


def face_stamps(b, J, cam, face):
    """Returns list of (px, py, slot) for this face in this camera."""
    F = FACES[face]
    hc, hr = J['head'], b['hr']
    out = []

    def proj(p):
        cx = p @ cam.right; cy = p @ cam.up
        return cam.pivot[0] + cx * cam.scale, cam.pivot[1] - cy * cam.scale

    def facing(local):
        nrm = local / np.linalg.norm(local)
        return cam.to_cam(nrm)[2]

    def on_head(x, y):
        z = math.sqrt(max(0.1, (hr * 0.95) ** 2 * (1 - (x / (hr * 0.93)) ** 2 - (y / hr) ** 2)))
        return V(x, y, z)

    eye_y = -0.9
    for sx in (1, -1):
        # mirror stamps for the other eye so faces stay symmetric
        loc = on_head(sx * F['eye_dx'], eye_y)
        if facing(loc) < 0.28:
            continue
        px, py = proj(hc + loc)
        ex, ey = int(math.floor(px)), int(math.floor(py))
        for dx, dy, slot in F['eye']:
            out.append((ex + (dx if sx < 0 else -dx), ey + dy, slot))
        if F['brow']:
            for dx, dy, slot in F['brow']:
                out.append((ex + (dx if sx < 0 else -dx), ey - 2 + dy, slot))
        if F['blush']:
            out.append((ex + (-1 if sx < 0 else 1), ey + 2, 11))
    loc = on_head(0.0, -3.6)
    if facing(loc) > 0.3:
        px, py = proj(hc + loc)
        mx, my = int(math.floor(px)), int(math.floor(py))
        for dx, dy, slot in F['mouth']:
            out.append((mx + dx - (len(F['mouth']) > 1), my + dy, slot))
    else:
        # profile: mouth sits on the cheek edge
        for sx in (1, -1):
            loc = on_head(sx * 3.2, -3.6)
            if facing(loc) > 0.0 and abs(cam.to_cam(loc / np.linalg.norm(loc))[0]) > 0.5:
                px, py = proj(hc + loc)
                out.append((int(math.floor(px)), int(math.floor(py)), 10))
                break
    return out


# --------------------------------------------------------------- facial hair

def part_beard(b, J, style):
    """Beards and moustaches for older men (hair palette)."""
    L = 'beard'
    hc, hr = J['head'], b['hr']
    sway = J['sway']
    chin = hc + V(0, -hr * 0.78, hr * 0.55)
    prims = []
    if style in ('moustache', 'goatee', 'full', 'long'):
        for sx in (1, -1):
            prims.append(C(L, hc + V(sx * 0.5, -hr * 0.47, hr * 0.86), hc + V(sx * 2.3, -hr * 0.62, hr * 0.66), 0.55, 0.4))
    if style == 'goatee':
        prims.append(C(L, chin, chin + V(-sway * 0.3, -2.6, 0.5), 1.1, 0.5, shade=_strands(chin, 5)))
    elif style == 'full':
        prims.append(E(L, hc + V(0, -hr * 0.72, hr * 0.25), V(hr * 0.75, hr * 0.42, hr * 0.62),
                       cut=[B('x', hc + V(0, -hr * 0.1, hr * 1.0), V(hr * 0.5, hr * 0.42, 2.0), 0.6)],
                       shade=_strands(hc, 7)))
    elif style == 'long':
        prims += [E(L, hc + V(0, -hr * 0.72, hr * 0.3), V(hr * 0.62, hr * 0.38, hr * 0.55),
                    cut=[B('x', hc + V(0, -hr * 0.1, hr * 1.0), V(hr * 0.5, hr * 0.42, 2.0), 0.6)], shade=_strands(hc, 7)),
                  C(L, chin + V(0, -0.5, 0), chin + V(-sway * 0.6, -6.5 * b['hs'], 0.8), 1.8, 0.6, blend=0.8, shade=_strands(chin, 5))]
    return prims


BEARDS = ['moustache', 'goatee', 'full', 'long']
