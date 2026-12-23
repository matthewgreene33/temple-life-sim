"""Stances and animations. A stance is a few joints, foot targets and wing numbers; every part follows."""
import numpy as np

V = lambda *a: np.array(a, float)

STAND = dict(
    pelvis=(0, 51, -15), belly=(0, 53, -3), chest=(0, 56, 10), head=(0, 101, 27),
    pitch=8.0, yaw=0.0, roll=0.0, gape=0.0, bow=1.0,
    feet=((7.5, 0, 3), (7.5, 0, -6)), curl=(0.0, 0.0),
    open=0.0, raise_=8.0, sweep=0.0, sway=.35, wag=0.0, blink=0.0, gust=0.0,
)


def pose(**moves):
    st = {}
    for k, v in {**STAND, **moves}.items():
        k = 'raise' if k == 'raise_' else k
        if k == 'feet':
            st[k] = [V(*p) for p in v]
        elif k == 'curl':
            st[k] = list(v)
        elif isinstance(v, (tuple, list, np.ndarray)):
            st[k] = V(*v)
        else:
            st[k] = float(v)
    return st


STANCES = {
    'stand': {},
    'poise': dict(open=.06, raise_=12.0, chest=(0, 57, 11), head=(0, 104, 31), pitch=13, gape=5, bow=1.15,
                  feet=((9, 0, 8), (9, 0, -9))),
    'menace': dict(open=.66, raise_=32.0, sweep=6.0, chest=(0, 57, 12), belly=(0, 52, -2), pelvis=(0, 47, -15), head=(0, 96, 40),
                   pitch=16, gape=13, bow=.95, feet=((14, 0, 9), (14, 0, -10))),
    'loom': dict(open=.8, raise_=46.0, sweep=4.0, chest=(0, 62, 8), head=(0, 112, 22), pitch=20, gape=16, bow=1.25, feet=((13, 0, 7), (13, 0, -9))),
    'stalk': dict(open=.55, raise_=42.0, chest=(0, 50, 15), belly=(0, 49, 0), pelvis=(0, 49, -15), head=(0, 75, 58), pitch=8, gape=14, bow=.75,
                  feet=((14, 0, 16), (14, 0, -15))),
    'one_leg': dict(feet=((5, 0, -2), (6, 34, 2)), curl=(0, .8), head=(0, 98, 22), pitch=12),
    'display': dict(open=1.0, raise_=30.0, head=(0, 108, 20), pitch=-22, gape=10, bow=.8),
    'guard': dict(open=.62, raise_=4.0, sweep=14.0, chest=(0, 50, 12), belly=(0, 49, -2), head=(0, 68, 44), pitch=14, bow=.7,
                  feet=((12, 0, 8), (12, 0, -14))),
}


def mix(a, b, t):
    out = {}
    for k in a:
        if k in ('feet', 'curl'):
            out[k] = [p + (q - p) * t for p, q in zip(a[k], b[k])]
        else:
            out[k] = a[k] + (b[k] - a[k]) * t
    return out


def shift(st, move, keys=('pelvis', 'belly', 'chest', 'head')):
    for k in keys:
        st[k] = st[k] + V(*move)


ANIMS = {'idle': (8, 6), 'walk': (12, 12), 'strike': (10, 12), 'gale': (10, 11), 'dance': (12, 9), 'fly': (8, 11)}   # frames, fps


def idle(i, n):
    t = 2 * np.pi * i / n
    st = pose(wag=t, sway=.7)
    shift(st, (0, .9 * np.sin(t), 0), ('belly', 'chest'))
    st['head'] += (3.0 * np.sin(t - .7), 1.8 * np.sin(t - 1.2), 2.0 * np.cos(t - .7))
    st['yaw'] = 12.0 * np.sin(t - .5)
    st['roll'] = 4.0 * np.sin(t - 1.4)
    st['open'] = .05 + .04 * np.sin(t - .4)
    st['blink'] = 1.0 if i == 5 else 0.0
    return st


def walk(i, n):
    """The high, deliberate stalk: the foot curls as it lifts and the head pumps once per step."""
    t = i / n
    w = 2 * np.pi * t
    st = pose(wag=w, sway=.55)
    for k in (0, 1):
        u = (t + .5 * k) % 1.0
        x = 7.5
        if u < .6:
            st['feet'][k] = V(x, 0, 14 - 28 * u / .6)
            st['curl'][k] = 0.0
        else:
            v = (u - .6) / .4
            st['feet'][k] = V(x, 17 * np.sin(np.pi * v), -14 + 28 * v * v * (3 - 2 * v))
            st['curl'][k] = .75 * np.sin(np.pi * v)
    shift(st, (1.8 * np.sin(w), 1.8 * np.cos(2 * w), 0), ('pelvis', 'belly', 'chest'))
    st['head'] += (.8 * np.sin(w), 1.2 * np.cos(2 * w + 1), 5.5 * np.sin(2 * w))
    st['roll'] = 2.0 * np.sin(w)
    return st


def keyed(keys, i):
    for (f0, a), (f1, b) in zip(keys, keys[1:]):
        if f0 <= i <= f1:
            t = (i - f0) / (f1 - f0)
            return mix(a, b, t * t * (3 - 2 * t))
    return keys[-1][1]


def strike(i, n):
    """Neck drawn back like a bowstring, then the whole bird drives the beak down."""
    ready = pose(**STANCES['guard'])
    coil = pose(open=.8, raise_=38.0, chest=(0, 58, 2), belly=(0, 54, -9), pelvis=(0, 50, -20), head=(0, 104, -2), pitch=18, gape=8, bow=1.5,
                feet=((11, 0, 6), (11, 0, -12)))
    stab = pose(open=.75, raise_=-18.0, sweep=-10.0, chest=(0, 46, 22), belly=(0, 47, 7), pelvis=(0, 48, -9), head=(0, 30, 70), pitch=26, gape=16, bow=.05,
                feet=((13, 0, 18), (13, 0, -16)))
    st = keyed([(0, ready), (3, coil), (4, coil), (5, stab), (6, stab), (10, ready)], i)
    st['wag'] = 2 * np.pi * i / n
    return st


def gale(i, n):
    """Both wings raised high, then clapped forward to throw a wind."""
    ready = pose()
    up = pose(open=1.0, raise_=62.0, sweep=-14.0, chest=(0, 60, 8), head=(0, 110, 12), pitch=-12, gape=12, feet=((9, 0, 5), (9, 0, -8)))
    beat = pose(open=1.0, raise_=-24.0, sweep=44.0, chest=(0, 51, 14), belly=(0, 50, 0), pelvis=(0, 49, -13), head=(0, 80, 48), pitch=12, gape=26, bow=.6,
                feet=((11, 0, 10), (11, 0, -10)), gust=1.0)
    rest = mix(beat, ready, .5)
    st = keyed([(0, ready), (3, up), (4, up), (6, beat), (7, rest), (9, ready)], i)
    st['wag'] = 2 * np.pi * i / n
    return st


def dance(i, n):
    """The courtship dance: bow, spring off the ground with wings open, land, toss the head."""
    ready = pose(open=.55, raise_=22.0)
    bowed = pose(open=.8, raise_=-6.0, chest=(0, 45, 13), belly=(0, 45, 0), pelvis=(0, 46, -13), head=(0, 42, 52), pitch=16, bow=.6, feet=((11, 0, 6), (11, 0, -8)))
    spring = pose(open=1.0, raise_=52.0, chest=(0, 82, 8), belly=(0, 79, -4), pelvis=(0, 76, -16), head=(0, 134, 14), pitch=-24, gape=18,
                  feet=((12, 22, 8), (9, 34, -6)), curl=(.5, .8))
    land = pose(open=1.0, raise_=14.0, sweep=8.0, chest=(0, 50, 10), belly=(0, 48, -3), pelvis=(0, 47, -15), head=(0, 92, 30), feet=((14, 0, 8), (14, 0, -10)))
    st = keyed([(0, ready), (2, bowed), (3, bowed), (5, spring), (6, spring), (8, land), (10, ready), (12, ready)], i)
    st['yaw'] = 16 * np.sin(2 * np.pi * i / n)
    st['wag'] = 2 * np.pi * i / n
    return st


def fly(i, n):
    w = 2 * np.pi * i / n
    bob = -3.5 * np.sin(w)
    st = pose(open=1.0, raise_=10 + 40 * np.sin(w), sweep=6 * np.cos(w), chest=(0, 74 + bob, 10), belly=(0, 72 + bob, -4),
              pelvis=(0, 71 + bob, -17), head=(0, 92 + bob * .5, 52), pitch=8, bow=.15,
              feet=((6, 46 + bob, -52), (6, 44 + bob, -56)), curl=(.45, .45), wag=w, sway=.9)
    return st


def stance(anim, frame):
    n = ANIMS[anim][0]
    return {'idle': idle, 'walk': walk, 'strike': strike, 'gale': gale, 'dance': dance, 'fly': fly}[anim](frame % n, n)
