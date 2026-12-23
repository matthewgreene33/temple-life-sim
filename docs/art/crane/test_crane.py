"""python docs/art/crane/test_crane.py"""
import os, sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from crane import paint as P  # noqa: E402
from crane.anatomy import LAYERS  # noqa: E402
from crane.motion import ANIMS, STANCES  # noqa: E402

checked, bad = 0, []


def check(label, facing='battle', **kw):
    global checked
    a = P.render(P.spec(**kw), facing)
    ys, xs = np.nonzero(a[..., 3])
    if not (len(ys) > 1500 and xs.min() > 0 and ys.min() > 0 and xs.max() < P.SIZE[0] - 1 and ys.max() < P.SIZE[1] - 1):
        bad.append((label, facing, kw))
    checked += 1


# every choice of every layer renders and stays on the canvas
for layer, choices in LAYERS.items():
    for c in choices:
        check(layer, **{layer: c, 'stance': 'display'})
for p in P.PATTERNS:
    check('pattern', pattern=p)
for s in STANCES:
    for f in P.FACINGS:
        check('stance', f, stance=s)
# one wing, shut or open: the same feathers exist, so whatever is painted on them is there both ways
for w in LAYERS['wings']:
    counts = {len(P.model_of(P.spec(wings=w, stance=st))['C'].info) for st in ('stand', 'guard', 'display')}
    assert len(counts) == 1, (w, counts)
# the biggest dressing through every frame of every animation, seen from both sides
big = dict(wings='long', back='banners', crest='antlers', aura='orbs', tail='phoenix', species='sarus')
for a, (n, _) in ANIMS.items():
    for i in range(n):
        for f in ('battle', 'right'):
            check(a, f, anim=a, frame=i, **big)
for m in P.universal():
    check(m, materials={k: m for k in ('body', 'covert', 'flight', 'tail', 'eyes')})
rng = np.random.default_rng(1)
for i in range(30):
    s = P.roll(rng, i % 2 == 1)
    check('roll', **s)
assert np.array_equal(P.render(P.spec()), P.render(P.spec()))          # same spec, same picture
assert not bad, bad[:20]
print('crane ok:', checked, 'renders,', len(P.universal()), 'materials')
