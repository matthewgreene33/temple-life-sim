"""The Great Ape's living-material effects and auras, hung on a cat. The Ape's own functions are called, so
thunder, living fire and the rest look and move exactly as they do on it; only the body they are hung on differs."""
import numpy as np

from ape import anatomy as AA

from .anatomy import TAIL, V, on_back, unit

FIRE = ('living_flame', 'fire')
LIVE = (*FIRE, 'thunder', 'plague', 'ice', 'pure_ice', 'stone', 'stone_slab', 'blossoming_thicket', 'living_bone', 'mist', 'living_darkness')


def _on_cat(fn, S, st, B, *more):
    """Run an Ape function with the cat's idea of where a back is."""
    ape_body = dict(head=st['head'], belly=st['belly'], chest=st['chest'],
                    worn={i: (st['limbs']['f', i][1], st['limbs']['f', i][2], B['limb'], .8 * B['limb']) for i in (0, 1)})
    ape_back = AA.on_back
    AA.on_back = lambda _st, _B, t, a, sink=2.0: on_back(st, B, t, a, sink)
    try:
        return fn(S, ape_body, dict(B, chest=(B['chest'],) * 3), *more)
    finally:
        AA.on_back = ape_back


def flame_mane(S, st, B):
    """The Ape's mane of living fire, drawn down to a cat's size so the face and haunches still read."""
    first = len(S.prims)
    _on_cat(AA.flame_mane, S, st, B)
    mid = on_back(st, B, .42, 0)[0]
    for p in S.prims[first:]:                            # all cones: ends shrink toward the back, radii with them
        p.update(a=mid + (p['a'] - mid) * .74, b=mid + (p['b'] - mid) * .74, r1=p['r1'] * .74, r2=p['r2'] * .74)


def cloud(S, st, B):
    _on_cat(AA.cloud, S, st, B)


def spirit_orbs(S, st, B):
    _on_cat(AA.spirit_orbs, S, st, B)


def crystals(S, st, B):
    _on_cat(AA.back_crystals, S, st, B)


def tongue(S, q, way, h, w, beat, grp):
    """One lick of living fire with an ember above it, the same shape the Ape's limbs carry."""
    h *= 1 + .18 * np.sin(beat)
    mid = q + way * h * .45 + V(np.sin(beat + 1.2) * h * .1, 0, 0)
    tip = mid + V(0, h * .55, -h * .12) + V(np.sin(beat + 2.4) * h * .16, 0, 0)
    S.cone('fx_flame', grp, q, mid, w, w * .7, blend=2)
    S.cone('fx_flame', grp, mid, tip, w * .7, .2, blend=2)
    S.ball('fx_hot', grp + 1, tip + V(0, h * (.1 + .5 * ((beat / (2 * np.pi)) % 1.0)), 0), (1.1, 1.4, 1.1))


def living(S, st, B, mats):
    """Effects for whatever living materials the cat is made of. Returns the see-through veils."""
    coat = mats.get('coat')
    other = next((mats[k] for k in ('stripes', 'mane') if mats.get(k) in LIVE), None)
    on = {coat, other}
    if not on & set(LIVE):
        return []
    veils = _on_cat(AA.effects, S, st, B, dict(materials={'coat': coat, 'skin': other}))
    if on & set(FIRE):                                   # a cat also burns from its tail, hocks and mane
        line = st['tail_line']
        tongue(S, line[-1], V(0, 1, 0), 22, 4.2, B['phase'] + .7, TAIL + 400)
        for i in (0, 1):
            side = -1 if i == 0 else 1
            tongue(S, st['limbs']['h', i][2], unit(V(side * .5, 1, -.4)), 15, 3.2, B['phase'] + 2.3 * i, TAIL + 402 + 2 * i)
        if set((coat, mats.get('mane'))) & set(FIRE):
            for n, a in enumerate(np.linspace(-2.0, 2.0, 7)):
                q = st['head'] + V(np.sin(a) * 13, np.cos(a) * 11, -9)
                tongue(S, q, unit(V(np.sin(a), np.cos(a) + .4, -.5)), 19, 3.8, B['phase'] + n * 1.7, TAIL + 410 + 2 * n)
    return veils
