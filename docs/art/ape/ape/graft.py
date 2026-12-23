"""Chimera side test: the Great Tortoise's own legs, moved and scaled onto the Ape's hips. They are the real
Tortoise primitives (same marcher, same prim format), so this is a graft in 3D, not a pasted picture."""
import numpy as np
from tortoise import anatomy as TA
from tortoise.legs import apply_legs

from .anatomy import STANCES


def legs(S, st, profile='elephantine'):
    donor = TA.build(apply_legs(TA.A(), profile))
    for i, side in ((0, 'r'), (1, 'l')):                        # tortoise 'l' is +x, which is our leg 1
        mine = [(p, o) for p, o in zip(donor['prims'], donor['owner']) if o in (f'h{side}_leg', f'h{side}_leg_claws')]
        root = mine[0][0]['a'].copy()                           # the donor's hip
        hip = np.array(st['legs'][i][0], float) * (-1 if i == 0 else 1, 1, 1)
        k = hip[1] / root[1]                                    # ground maps to ground
        side_x = -1 if i == 0 else 1                            # follow the Ape's stepping foot
        rest = np.array(STANCES['guard' if st['lean'] < 10 else 'rest']['legs'][i][2], float) * (side_x, 1, 1)
        foot = np.array(st['legs'][i][2], float) * (side_x, 1, 1) - rest
        high = max(hip[1], 1.0)

        def bend(q):                                            # hips stay with the body, soles go with the step
            w = np.clip(1.0 - q[1] / high, 0.0, 1.0)
            return q + foot * w

        for p, o in mine:
            q = dict(p, a=bend((p['a'] - root) * k + hip), o=p['o'] * k, blend=p['blend'] * k, pamp=p['pamp'] * k,
                     psize=p['psize'] * k, grp=40 + i)
            if p['kind'] == 0:
                q['b'] = p['b'] * k
            else:
                q['b'] = bend((p['b'] - root) * k + hip)
                q['r1'], q['r2'] = p['r1'] * k, p['r2'] * k
            S.prims.append(q)
            S.owner.append('turtle_claw' if o.endswith('claws') else 'turtle_leg')


def reined(p, limit=48.0):
    """Ease in anything reaching past `limit` forward, so the full strike stays on the beast canvas."""
    if p[2] > limit:
        p = p.copy()
        p[2] = limit + (p[2] - limit) * .35
    return p


def scythes(S, st, anim='idle', frame=0, size=1.75):
    """The Great Mantis's scythe arms in place of the Ape's own, posed by the Mantis's own animation."""
    if anim == 'gorilla':
        return stride_scythes(S, st, size)
    import mantis_material_gallery as G
    parts = G.model(anim, frame, anatomy=True)
    for i, name in ((0, 'arm_right'), (1, 'arm_left')):         # the Mantis 'right' arm is at -x, like our arm 0
        side = -1 if i == 0 else 1
        shoulder = np.array(st['arms'][i][0], float) * (side, 1, 1) + (side * 4.0, -2.0, 3.0)
        root = np.array(parts[name][0].args[0], float)
        S.ball('scythe', 50 + i, shoulder, (8.5, 8.0, 8.5), blend=2)
        for n, prim in enumerate(parts[name]):
            a, b, ra, rb = prim.args
            a, b = (reined((np.array(p, float) - root) * size + shoulder) for p in (a, b))
            S.cone('scythe_spine' if n >= 5 else 'scythe', 50 + i + 2 * (n >= 4), a, b, ra * size, rb * size, blend=1.0 if n < 4 else 0)


def stride_scythes(S, st, size=1.75):
    """The scythes walking as the Ape's arms do: they step on the folded joint, blades tucked back."""
    for i in (0, 1):
        side = -1 if i == 0 else 1
        sh, el, wr = (np.array(p, float) * (side, 1, 1) for p in st['arms'][i][:3])
        sh = sh + (side * 4.0, -2.0, 3.0)
        wr = wr + (side * 3.0, -1.0, 2.0)
        mid = el + (wr - el) * .45 + (side * 1.0, 1.5, 0)
        fold, tip = wr + (side * 10.0, 15.0, -4.0), wr + (side * 17.0, 7.0, -17.0)
        S.ball('scythe', 50 + i, sh, (8.5, 8.0, 8.5), blend=2)
        for a, b, ra, rb, g in ((sh, el, 2.6, 1.9, 0), (el, mid, 2.1, 3.7, 0), (mid, wr, 3.7, 2.0, 0),
                                (wr, fold, 2.2, 1.6, 2), (fold, tip, 1.6, .25, 2)):
            S.cone('scythe', 50 + i + g, a, b, ra * size, rb * size, blend=1.0 if not g else 0)
        for t in (.3, .55, .8):                                 # the spines along the blade
            p = wr + (fold - wr) * t
            S.cone('scythe_spine', 54 + i, p, p + (side * 5.0, -2.0, -2.0), 1.0 * size, .25 * size, blend=0)
