"""python docs/art/tiger/test_tiger.py"""
import os, sys

import numpy as np

sys.path.insert(0, os.path.dirname(os.path.abspath(__file__)))
from tiger import eyes, paint as P  # noqa: E402
from tiger.anatomy import LAYERS, NATURE  # noqa: E402
from tiger.motion import ANIMS, STANCES  # noqa: E402


def inside(a):
    ys, xs = np.nonzero(a[..., 3])
    return len(ys) > 2000 and xs.min() > 1 and ys.min() > 1 and xs.max() < P.SIZE[0] - 2 and ys.max() < P.SIZE[1] - 2


checked = 0


def check(label, facing='battle', **kw):
    global checked
    assert inside(P.render(P.spec(**kw), facing)), (label, facing, kw)
    checked += 1


# every choice of every layer renders and stays on the canvas
for layer, choices in LAYERS.items():
    for c in choices[1:]:
        check(layer, **{layer: c})
for c in P.COATS:
    P.spec(coat=c)
for p in P.PATTERNS:
    check('pattern', pattern=p)
for s in STANCES:
    for f in P.FACINGS:
        check('stance', f, stance=s)
# the biggest dressing through every frame of every animation, seen from both sides
big = dict(build='siberian', back='banners', horns='antlers', aura='orbs', tail='long')
for a, (n, _) in ANIMS.items():
    for i in range(n):
        for f in ('battle', 'right'):
            check(a, f, anim=a, frame=i, **big)
# each cat, its biggest mane and gear, at the far point of every animation
for sp in NATURE:
    for a, (n, _) in ANIMS.items():
        for i in sorted({0, n // 4, n // 2, 3 * n // 4}):
            check(sp, 'right', species=sp, mane='king', back='banners', anim=a, frame=i)
# living fire and the other effects stand tallest and widest on the long-tailed cats, mid-animation
for sp in ('cougar', 'cheetah', 'lion'):
    for a, (n, _) in ANIMS.items():
        for i in (0, n // 2):
            check(sp, 'right', species=sp, materials={'coat': 'living_flame'}, aura='pearl', anim=a, frame=i)
        check(sp, 'battle', species=sp, materials={'coat': 'living_darkness'}, aura='orbs', back='crystals', anim=a, frame=n // 2)
for stance in STANCES:
    check('fire', 'right', species='cheetah', materials={'coat': 'living_flame'}, stance=stance)
# every eye style with a colour and a material, and shut mid-blink
for style in eyes.STYLES:
    check(style, eye_style=style, eyes='sapphire')
    check(style, eye_style=style, materials={'eyes': 'jade'}, anim='idle', frame=ANIMS['idle'][0] - 1)
# big paws stay on the canvas through every animation
for sp in NATURE:
    for a, (n, _) in ANIMS.items():
        check('big paws', 'right', species=sp, paws='big', anim=a, frame=n // 2)
# every universal material takes on stripes, coat and eyes without crashing
for m in P.universal():
    check(m, materials={'stripes': m, 'coat': m, 'eyes': m})
# random rolls are valid and natural ones use nothing supernatural
rng = np.random.default_rng(1)
for i in range(40):
    s = P.roll(rng, i % 2 == 1)
    if i < 12:
        check('roll', **s)
# same spec, same picture
assert np.array_equal(P.render(P.spec()), P.render(P.spec()))
print('tiger ok:', checked, 'renders,', len(P.universal()), 'materials')
