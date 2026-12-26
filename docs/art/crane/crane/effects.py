"""The Great Ape's living-material effects, hung on a crane, plus fire and ice along the wings."""
import numpy as np

from ape import anatomy as AA
import tiger.anatomy  # noqa: F401  (tiger.effects and tiger.anatomy import each other; anatomy goes first)
from tiger.effects import FIRE, LIVE, tongue

from .anatomy import GEAR, V, unit


def _on_crane(st, B, fn):
    """Run an Ape function with the crane's idea of where a back and limbs are."""
    k = B['body']
    back = dict(head=st['head_at'], belly=st['belly'], chest=st['chest'],
                worn={i: (st['wings'][i][1], st['wings'][i][2], k, k * .7) for i in (0, 1)})

    def on_back(_st, _B, t, a, sink=2.0):
        pel, belly, chest = st['pelvis'], st['belly'], st['chest']
        at = pel + (belly - pel) * (t / .5) if t < .5 else belly + (chest - belly) * ((t - .5) / .5)
        d = V(np.sin(a), np.cos(a), 0)
        return at + d * (float(np.interp(t, (0, .5, 1), (9.5, 12.8, 11.5))) * k - sink), d
    was = AA.on_back
    AA.on_back = on_back
    try:
        return fn(back, dict(phase=B['phase'], chest=(k * .7,) * 3))
    finally:
        AA.on_back = was


def living(C, st, B, mats):
    S = C.S
    on = {mats.get(k) for k in ('body', 'flight', 'covert', 'tail')} & set(LIVE)
    if not on:
        return []
    main = mats.get('body') if mats.get('body') in LIVE else sorted(on)[0]
    other = next((m for m in sorted(on) if m != main), None)
    veils = _on_crane(st, B, lambda body, bb: AA.effects(S, body, bb, dict(materials={'coat': main, 'skin': other})))
    if on & set(FIRE):                                           # the wings and crown burn too
        for i in (0, 1):
            sh, el, wr, tip, up = st['wings'][i]
            side = -1 if i == 0 else 1
            for n, (q, h) in enumerate(((el, 17), (wr, 22), (tip, 26))):
                tongue(S, q + up * 2, unit(V(side * .35, 1, -.45)), h, 3.6, B['phase'] + n * 1.7 + i, GEAR + 110 + 2 * n + 6 * i)
        tongue(S, st['head_at'] + V(0, 5, -3), unit(V(0, 1, -.45)), 16, 3.0, B['phase'], GEAR + 124)
    return veils
