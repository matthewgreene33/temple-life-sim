"""Stances and animations. A stance is a handful of joints and paw targets; the legs are solved from them,
so every part and accessory follows."""
import numpy as np

V = lambda *a: np.array(a, float)

# paw targets are written for the +x side and mirrored; 0 is screen left seen from the front
REST = dict(
    pelvis=(0, 40, -33), belly=(0, 39, -13), chest=(0, 41, 11), hump=(0, 51, 7), neck=(0, 50, 24), head=(0, 55, 40),
    pitch=4.0, yaw=0.0, roll=0.0, gape=0.0,
    fore=((15.5, 4.6, 28), (15.5, 4.6, 19)), hind=((15, 4.4, -30), (15, 4.4, -40)),
    fore_pitch=(0.0, 0.0), hind_pitch=(0.0, 0.0), claws=(0.0, 0.0),
    tail=((0, -3, -13), (0, -14, -24), (0, -15, -39), (0, -4, -48), (0, 9, -47)), sway=.35, wag=0.0,
    blink=0.0, slash=0.0, roar=0.0,
)


def pose(**moves):
    st = {}
    for k, v in {**REST, **moves}.items():
        if k in ('fore', 'hind', 'tail'):
            st[k] = [V(*p) for p in v]
        elif k in ('fore_pitch', 'hind_pitch', 'claws'):
            st[k] = list(v)
        elif isinstance(v, (tuple, list, np.ndarray)):
            st[k] = V(*v)
        else:
            st[k] = float(v)
    return st


STANCES = {
    'rest': {},
    'prowl': dict(pelvis=(0, 39, -29), belly=(0, 36, -11), chest=(0, 35, 10), hump=(0, 47, 6), neck=(0, 40, 22), head=(0, 39, 40), pitch=-2,
                  fore=((16, 4.6, 30), (16, 4.6, 20)), tail=((0, -5, -13), (0, -17, -25), (0, -22, -40), (0, -16, -52), (0, -4, -55))),
    'sit': dict(pelvis=(0, 20, -20), belly=(0, 29, -9), chest=(0, 45, 6), hump=(0, 55, -1), neck=(0, 58, 10), head=(0, 66, 20), pitch=2,
                fore=((11, 4.6, 20), (11, 4.6, 20)), hind=((18, 4.4, -12), (18, 4.4, -12)),
                tail=((5, -10, -7), (20, -16, -4), (26, -18, 12), (18, -18, 28), (4, -16, 34)), sway=.12),
}


def mix(a, b, t):
    out = {}
    for k in a:
        if k in ('fore', 'hind', 'tail'):
            out[k] = [p + (q - p) * t for p, q in zip(a[k], b[k])]
        elif isinstance(a[k], list):
            out[k] = [p + (q - p) * t for p, q in zip(a[k], b[k])]
        else:
            out[k] = a[k] + (b[k] - a[k]) * t
    return out


def shift(st, move, keys=('pelvis', 'belly', 'chest', 'hump', 'neck', 'head')):
    for k in keys:
        st[k] = st[k] + V(*move)


ANIMS = {'idle': (8, 6), 'walk': (12, 12), 'swipe': (10, 12), 'pounce': (10, 11), 'roar': (10, 10)}   # frames, fps


def idle(i, n):
    t = 2 * np.pi * i / n
    st = pose(wag=t, sway=.7)
    breath = np.sin(t)
    shift(st, (0, .9 * breath, 0), ('chest', 'hump'))
    shift(st, (0, .5 * breath, 0), ('belly', 'neck'))
    st['head'] += (1.6 * np.sin(t - .6), 1.3 * np.sin(t - .9), 0)
    st['yaw'] = 7.0 * np.sin(t - .6)
    st['roll'] = 3.0 * np.sin(t - 1.6)
    st['blink'] = 1.0 if i == 5 else 0.0
    return st


def walk(i, n):
    """Four-beat walk: hind, fore on one side, then the other. Each paw is down for 64% of the cycle."""
    t = i / n
    w = 2 * np.pi * t
    st = pose(wag=w, sway=.55, pitch=1.0, head=(0, 48, 39), neck=(0, 46, 23))

    def stride(phase, reach, lift):
        u = (t + phase) % 1.0
        if u < .64:
            return V(0, 0, reach - 2 * reach * u / .64), 0.0
        v = (u - .64) / .36
        return V(0, lift * np.sin(np.pi * v), -reach + 2 * reach * v * v * (3 - 2 * v)), np.sin(np.pi * v)

    for k in (0, 1):
        d, up = stride(.5 * k + .75, 13.0, 9.0)
        st['fore'][k] += d
        st['fore_pitch'][k] = 48 * up
        d, up = stride(.5 * k, 13.0, 9.0)
        st['hind'][k] += d
        st['hind_pitch'][k] = 36 * up
    shift(st, (1.3 * np.sin(w), 1.3 * np.cos(2 * w), 0), ('belly', 'chest', 'neck', 'head'))
    st['hump'] += (1.3 * np.sin(w), 2.2 * np.cos(2 * w + .5), 0)
    st['pelvis'] += (-1.2 * np.sin(w), 1.4 * np.cos(2 * w + 1.8), 0)
    st['head'][1] -= .8 * np.cos(2 * w)
    st['roll'] = 2.5 * np.sin(w)
    return st


def keyed(keys, i):
    for (f0, a), (f1, b) in zip(keys, keys[1:]):
        if f0 <= i <= f1:
            t = (i - f0) / (f1 - f0)
            return mix(a, b, t * t * (3 - 2 * t))
    return keys[-1][1]


def swipe(i, n):
    """Weight back, one great paw cocked high, then raked across and down."""
    ready = pose(**STANCES['prowl'])
    cock = pose(pelvis=(0, 33, -29), belly=(0, 39, -12), chest=(2, 48, 5), hump=(2, 58, 0), neck=(1, 56, 15), head=(0, 58, 28), pitch=2, roll=-8, gape=24,
                fore=((17, 6, 17), (31, 66, 38)), fore_pitch=(0, -8), claws=(0, 1),
                tail=((0, -2, -13), (0, -8, -26), (0, -4, -40), (0, 10, -46), (0, 24, -40)))
    rake = pose(pelvis=(0, 38, -25), belly=(0, 36, -6), chest=(-2, 37, 17), hump=(-2, 48, 12), neck=(-2, 43, 29), head=(-3, 41, 43), pitch=8, yaw=-10, roll=7, gape=32,
                fore=((17, 4.6, 21), (-9, 13, 49)), fore_pitch=(0, 38), claws=(0, 1), slash=1,
                tail=((0, -3, -13), (6, -10, -26), (12, -12, -40), (15, -4, -50), (14, 8, -52)))
    follow = mix(ready, rake, 1.0)
    follow['fore'][1] = V(-13, 6, 40)
    follow['slash'] = .55
    st = keyed([(0, ready), (3, cock), (4, cock), (5, rake), (6, follow), (8, mix(follow, ready, .6)), (10, ready)], i)
    if i == 4:
        st['fore'][1] += (2, 3, -1)
    st['wag'] = 2 * np.pi * i / n
    return st


def pounce(i, n):
    ready = pose(**STANCES['prowl'])
    crouch = pose(pelvis=(0, 33, -33), belly=(0, 29, -15), chest=(0, 27, 5), hump=(0, 39, 1), neck=(0, 31, 17), head=(0, 29, 32), pitch=-5,
                  fore=((17, 4.6, 24), (17, 4.6, 20)), hind=((16, 4.4, -30), (16, 4.4, -30)),
                  tail=((0, -6, -13), (0, -16, -27), (0, -18, -42), (0, -8, -52), (0, 6, -53)))
    leap = pose(pelvis=(0, 47, -19), belly=(0, 50, -2), chest=(0, 55, 18), hump=(0, 64, 13), neck=(0, 63, 30), head=(0, 64, 45), pitch=8, gape=36,
                fore=((19, 36, 64), (19, 42, 60)), fore_pitch=(-22, -28), claws=(1, 1),
                hind=((15, 13, -45), (15, 17, -41)), hind_pitch=(65, 65),
                tail=((0, 2, -13), (0, 2, -27), (0, 4, -40), (0, 10, -50), (0, 20, -55)))
    land = pose(pelvis=(0, 43, -22), belly=(0, 36, -4), chest=(0, 32, 17), hump=(0, 44, 12), neck=(0, 36, 29), head=(0, 32, 43), pitch=4, gape=18,
                fore=((18, 4.6, 40), (18, 4.6, 37)), claws=(1, 1), slash=.7,
                tail=((0, 3, -13), (0, 6, -27), (0, 14, -38), (0, 27, -40), (0, 37, -33)))
    st = keyed([(0, ready), (2, crouch), (3, crouch), (5, leap), (7, land), (8, land), (10, ready)], i)
    st['wag'] = 2 * np.pi * i / n
    return st


def roar(i, n):
    ready = pose()
    draw = pose(chest=(0, 38, 8), neck=(0, 42, 20), head=(0, 40, 33), pitch=10, gape=4)
    full = pose(pelvis=(0, 38, -29), chest=(0, 44, 10), hump=(0, 55, 4), neck=(0, 58, 20), head=(0, 66, 32), pitch=-15, gape=46, roar=1,
                fore=((19, 4.6, 27), (19, 4.6, 27)), claws=(.7, .7),
                tail=((0, 0, -13), (0, -6, -27), (0, 0, -41), (0, 14, -47), (0, 28, -41)))
    st = keyed([(0, ready), (2, draw), (4, full), (7, full), (10, ready)], i)
    if 4 <= i <= 7:
        k = (-1) ** i
        st['head'] += (1.1 * k, .5 * k, 0)
        st['roll'] = 2.5 * k
        st['roar'] = 1.0 - .18 * (i - 4)
    st['wag'] = 2 * np.pi * i / n
    return st


def stance(anim, frame):
    n = ANIMS[anim][0]
    return {'idle': idle, 'walk': walk, 'swipe': swipe, 'pounce': pounce, 'roar': roar}[anim](frame % n, n)
