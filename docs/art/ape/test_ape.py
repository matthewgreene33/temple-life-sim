"""Every layer choice and 40 random apes render inside the canvas. Run: python docs/art/ape/test_ape.py"""
import os, sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from ape import paint as P  # noqa: E402


def inside(a):
    return a[..., 3].any() and not (a[0, :, 3].any() or a[-1, :, 3].any() or a[:, 0, 3].any() or a[:, -1, 3].any())


specs = [(f'{layer}={n}', P.spec(**{layer: n})) for layer, names in P.LAYERS.items() for n in names]
specs += [(f'material={m}', P.spec(materials={'coat': m})) for m in P.universal()]
rng = np.random.default_rng(1)
for i in range(40):
    s = P.roll(rng, supernatural=i % 2 == 1)
    if i % 2 == 0:
        assert not s['materials'] and all(s[k] not in v for k, v in P.SUPERNATURAL.items()), s
    specs.append((f'roll {i}', s))
bad = [(name, f) for name, s in specs for f in (('battle', 'left') if not name.startswith('material') else ('battle',))
       if not inside(P.render(s, f))]
print(len(specs), 'apes,', len(P.universal()), 'materials, off the canvas:', bad)
sys.exit(1 if bad else 0)
