"""Animations. Each frame is a stance (see anatomy.STANCES): joints move, the parts, clothes, back pieces
and effects hang on the joints, so every layer combination animates without extra work.

arms[0]/legs[0] are on screen left seen from the front; coordinates are written for the +x side and mirrored."""
import numpy as np

from .anatomy import STANCES

ANIMS = {'idle': (8, 6), 'walk': (8, 10), 'punch': (8, 11), 'kick': (8, 10), 'chest_beat': (8, 11)}   # frames, fps
JOINTS = ('pelvis', 'belly', 'chest', 'hump', 'head')


def pose(stance, **moves):
    """A copy of a stance with numbers as arrays, then moved: pelvis=(dx,dy,dz), arm0=..., and so on."""
    base = STANCES[stance]
    st = {k: np.array(base[k], float) for k in JOINTS}
    st['lean'] = float(base['lean'])
    st['turn'] = 0.0
    st['arms'] = [[np.array(a[0], float), np.array(a[1], float), np.array(a[2], float), np.array(a[3], float), a[4]] for a in base['arms']]
    st['legs'] = [[np.array(l[0], float), np.array(l[1], float), np.array(l[2], float), float(l[3])] for l in base['legs']]
    return st


def push(st, amount, joints=JOINTS, shoulders=True):
    """Move the trunk (and the shoulders that sit on it) by one offset."""
    for k in joints:
        st[k] = st[k] + amount
    if shoulders:
        for a in st['arms']:
            a[0] = a[0] + amount


def mix(a, b, t):
    out = {k: a[k] + (b[k] - a[k]) * t for k in (*JOINTS, 'lean', 'turn')}
    out['arms'] = [[p[j] + (q[j] - p[j]) * t for j in range(4)] + [q[4] if t > .5 else p[4]] for p, q in zip(a['arms'], b['arms'])]
    out['legs'] = [[p[j] + (q[j] - p[j]) * t for j in range(4)] for p, q in zip(a['legs'], b['legs'])]
    return out


def twist(st, degrees, share=1.0):
    """Turn the chest, shoulders, arms and head about the hips, the hips staying put. This is what keeps a
    swing from looking like arms moving on a statue."""
    a = np.radians(degrees)
    turn = np.array(((np.cos(a), 0, np.sin(a)), (0, 1, 0), (-np.sin(a), 0, np.cos(a))))
    about = st['pelvis']
    spin = lambda p: turn @ (p - about) + about
    for k in ('chest', 'hump', 'head'):
        st[k] = spin(st[k])
    st['belly'] = st['belly'] + (spin(st['belly']) - st['belly']) * .5
    for i, arm in enumerate(st['arms']):
        mirror = np.array((-1.0 if i == 0 else 1.0, 1, 1))
        for j in range(3):
            arm[j] = spin(arm[j] * mirror) * mirror
    st['turn'] += degrees * share


def hips(st, move):
    """Shift the pelvis over planted feet: the knees take up the difference."""
    st['pelvis'] = st['pelvis'] + move
    for k, leg in enumerate(st['legs']):
        mirror = np.array((-1.0 if k == 0 else 1.0, 1, 1))
        leg[0] = leg[0] + move * mirror
        leg[1] = leg[1] + move * mirror * .5 + np.array((-.35 * move[1] if move[1] < 0 else 0, 0, -.6 * move[1]))


def step(st, leg, move):
    """Move one foot (true x, up, forward)."""
    mirror = np.array((-1.0 if leg == 0 else 1.0, 1, 1))
    st['legs'][leg][2] = st['legs'][leg][2] + move * mirror
    st['legs'][leg][1] = st['legs'][leg][1] + move * mirror * .55


V = lambda *a: np.array(a, float)


def idle(i, n):
    st = pose('rest')
    t = 2 * np.pi * i / n
    breath = np.sin(t)
    sway = np.cos(t)
    hips(st, V(2.6 * sway, -1.2 - 1.2 * breath, 0))
    push(st, V(1.8 * sway, -.6, 0), ('belly', 'chest', 'hump', 'head'))
    twist(st, 3.5 * sway)
    push(st, np.array((0, 2.2 * breath, 0)), ('chest', 'hump'))
    st['belly'] += (0, .7 * breath, .6 * breath)
    st['head'] += (1.1 * np.sin(t - 1.2), 1.2 * np.sin(t - .7), 0)
    for a in st['arms']:
        a[1] += (.9 * breath, .5 * breath, 0)
    return st


def walk(i, n):
    """Knuckle walk: each hand moves with the opposite foot, planted longer than it swings."""
    st = pose('rest')
    t = i / n

    def stride(phase, reach, lift):
        u = (t + phase) % 1.0
        if u < .625:
            return np.array((0, 0, reach - 2 * reach * u / .625))
        v = (u - .625) / .375
        return np.array((0, lift * np.sin(np.pi * v), -reach + 2 * reach * v * v * (3 - 2 * v)))

    for k, a in enumerate(st['arms']):
        d = stride(.5 * k, 16.0, 14.0)
        a[2] += d
        a[1] += d * np.array((1, .55, .55))
        a[0] += d * np.array((0, .1, .22))
    for k, leg in enumerate(st['legs']):
        d = stride(.5 * (1 - k) + .06, 14.0, 12.0)
        leg[2] += d
        leg[1] += d * np.array((1, .8, .55))
    w = 2 * np.pi * t
    bob = np.array((3.4 * np.sin(w), 3.4 * np.cos(2 * w), 0))
    push(st, bob, ('belly', 'chest', 'hump', 'head'))
    st['pelvis'] += (-2.6 * np.sin(w), 2.4 * np.cos(2 * w + 1.6), 1.5 * np.sin(2 * w))
    for k, leg in enumerate(st['legs']):                        # the hip over the planted foot rides high
        leg[0] = leg[0] + V(-2.6 * np.sin(w) * (-1 if k == 0 else 1), 2.4 * np.cos(2 * w + 1.6) + 2.6 * np.sin(w) * (-1) ** k, 0)
    twist(st, 9.0 * np.cos(w))
    st['head'] += (-bob[0] * .7, -bob[1] * .5, 0)
    return st


def keyed(keys, i, n):
    """keys: list of (frame, stance), first and last frame included."""
    for (f0, a), (f1, b) in zip(keys, keys[1:]):
        if f0 <= i <= f1:
            t = (i - f0) / (f1 - f0)
            return mix(a, b, t * t * (3 - 2 * t))
    return keys[-1][1]


def punch(i, n):
    ready = pose('guard')
    wind = pose('guard')
    push(wind, np.array((-2.0, -2.0, -5)), ('chest', 'hump', 'head'))
    wind['arms'][0][1:3] = [np.array((41.0, 58, -22)), np.array((33.0, 57, -4))]
    wind['arms'][1][1:3] = [np.array((32.0, 58, 24)), np.array((17.0, 63, 42))]
    hit = pose('guard')
    push(hit, np.array((3.0, -3.0, 11)), ('chest', 'hump', 'head'))
    hit['pelvis'] += (0, -2, 4)
    hit['belly'] += (1, -2, 7)
    hit['arms'][0] = [np.array((20.0, 70, 14)), np.array((15.0, 73, 36)), np.array((2.0, 77, 62)), np.array((-.1, 0, 1.0)), 'fist']
    hit['arms'][1] = [np.array((23.0, 66, -2)), np.array((39.0, 50, -12)), np.array((28.0, 51, 8)), np.array((-.2, .3, 1.0)), 'fist']
    twist(wind, -24, .5)
    hips(wind, V(-3, -3, -5))
    twist(hit, 26, .45)
    hips(hit, V(2, -6, 9))
    step(hit, 0 if hit['legs'][0][2][2] > hit['legs'][1][2][2] else 1, V(0, 0, 13))
    over = mix(ready, hit, 1.08)
    return keyed([(0, ready), (2, wind), (3, hit), (4, over), (5, hit), (6, mix(hit, ready, .5)), (8, ready)], i, n)


def kick(i, n):
    ready = pose('guard')
    chamber = pose('guard')
    push(chamber, np.array((-4.0, 0, -4)), ('chest', 'hump', 'head'))
    chamber['pelvis'] += (-4, 1, 0)
    chamber['legs'][1][1:3] = [np.array((19.0, 40, 22)), np.array((15.0, 24, 12))]
    strike = pose('guard')
    push(strike, np.array((-6.0, -2.0, -12)), ('chest', 'hump', 'head'))
    strike['pelvis'] += (-5, 2, -2)
    strike['legs'][1][1:3] = [np.array((17.0, 50, 26)), np.array((13.0, 62, 52))]
    strike['legs'][1][3] = 0
    strike['arms'][0][1:3] = [np.array((44.0, 56, -14)), np.array((46.0, 62, 6))]
    strike['arms'][1][1:3] = [np.array((42.0, 52, 4)), np.array((48.0, 56, 22))]
    hips(chamber, V(0, -5, -2))
    twist(chamber, -16, .5)
    hips(strike, V(-2, -2, 6))
    twist(strike, 20, .5)
    push(strike, V(-3, 0, -4), ('chest', 'hump', 'head'))
    return keyed([(0, ready), (2, chamber), (3, strike), (5, strike), (6, chamber), (8, ready)], i, n)


def chest_beat(i, n):
    """Reared up, head thrown back, fists drumming the chest in turn."""
    st = pose('guard')
    push(st, np.array((0, 3.0, -2)), ('chest', 'hump', 'head'))
    st['head'] += (1.2 * (-1) ** (i // 2), 2.5, -1)
    for k in (0, 1):
        on = (i // 2) % 2 == k
        a = st['arms'][k]
        a[1] = np.array((39.0, 55, 6) if on else (42.0, 64, 4))
        a[2] = np.array((11.0, 62, 21) if on else (29.0, 72, 30))
        a[3] = np.array((-1.0, .25, -.15) if on else (-.55, .55, .55))
        a[4] = 'fist'
    down = i % 2 == 0
    hips(st, V(0, -5.0 if down else 0.0, 0))
    push(st, np.array((0, -3.5 if down else 1.0, 0)), ('belly', 'chest', 'hump', 'head'))
    twist(st, 11.0 * (-1) ** (i // 2) * (1.0 if down else .5), .6)
    return st


def stance(anim, frame):
    n = ANIMS[anim][0]
    return {'idle': idle, 'walk': walk, 'punch': punch, 'kick': kick, 'chest_beat': chest_beat}[anim](frame % n, n)
