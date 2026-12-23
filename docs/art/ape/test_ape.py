"""Every body, stance, part and random roll renders. Run: python docs/art/ape/test_ape.py"""
import os, sys
from dataclasses import replace

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ape import generator as G, parts as P  # noqa: E402


def inside(a):
    return a[..., 3].any() and not (a[0, :, 3].any() or a[-1, :, 3].any() or a[:, 0, 3].any() or a[:, -1, 3].any())


bad = []
for body in G.BODIES:
    for pose in G.POSES:
        for facing in G.FACINGS:
            if not inside(G.render(G.Spec(body=body, pose=pose), facing)):
                bad.append((body, pose, facing))
    for slot, choices in P.SLOTS.items():
        for name in choices:
            s = replace(G.Spec(body=body), **{slot: name})
            if not inside(G.render(s)):
                bad.append((body, slot, name))
rng = np.random.default_rng(1)
for i in range(60):
    s = G.roll(rng, supernatural=i % 2 == 1)
    if not inside(G.render(s)):
        bad.append(('roll', i, s))
    if i % 2 == 0:
        assert all(getattr(s, k) not in v for k, v in P.SUPERNATURAL.items()) and not s.materials, s
for m in G.universal():
    G.render(G.Spec(materials={'coat': m}))
print('universal materials:', len(G.universal()), ' touching the canvas edge:', len(bad))
for b in bad[:30]:
    print(' ', b)
sys.exit(1 if bad else 0)
