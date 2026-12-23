"""Pixel colour from the geometry buffers, the Tortoise way: smooth the light within each part, cut it
into five tones, ink silhouettes and depth steps, then paint eyes and mouth from head-local coordinates."""
import numpy as np
from tortoise.paint import ramp, tones, flatten, BG

from . import engine
from .anatomy import EYE_AT, EYE_R, FACE, EYES, TORSO, build

SIZE, PIVOT, SCALE = (288, 256), (144, 200), 1.66
FACINGS = {'down': 0, 'left': -90, 'right': 90, 'up': 180, 'battle': -25}
# outline, five tones dark to light, sheen. Muted like the Tortoise's natural skins.
COATS = {
    'umber': ramp('1a1311 2c201b 432f24 5d422f 7b593d 9d774f 9d774f'),
    'black': ramp('101114 1c1e24 2a2d35 3a3f49 4f5560 69707b 69707b'),
    'russet': ramp('1f100d 3d1c14 5e2b1b 823e22 a5562c c4743a c4743a'),
    'grey': ramp('1b1c1b 34352f 4f5047 6d6e61 8d8e7d aead99 aead99'),
}
SKIN = ramp('1c1716 332a27 4a3d37 645249 80695c 9c8371 9c8371')
NAIL = ramp('14100f 1c1716 332a27 4a3d37 80695c a99a80 a99a80')
EYEC = dict(lid=(30, 24, 22), iris=(214, 140, 40), rim=(128, 72, 26), pupil=(24, 18, 16), shine=(255, 244, 214))


def render(stance='rest', facing='battle', coat='umber'):
    model = build(stance)
    c = engine.capture(model['prims'], FACINGS[facing], SIZE, PIVOT, SCALE)
    cov = c['cov']
    names = np.array(model['owner'] + [''])
    pid = np.clip(c['pid'], -1, len(names) - 1)
    own = np.where(cov, names[pid], '')
    grp = c['grp']

    soft = flatten(c['light'], grp * 8 + (own == 'fur'), cov)
    fur = own == 'fur'
    light = np.where(fur, .72 * c['light'] + .28 * soft, soft)
    light = (light - .5) * np.where(fur, 1.55, 1.3) + np.where(fur, .47, .49) - .18 * c['ao']
    tt = tones(light)

    pal = np.where(fur, 0, np.where(own == 'nail', 2, 1))
    ramps = np.stack([COATS[coat], SKIN, NAIL])
    tt = np.where(own == 'hollow', 1, tt)
    tt = np.clip(tt, 1, 5)

    # where one limb or part passes in front of another, the farther pixel steps down two tones
    depth = np.where(cov, c['depth'], 1e9)
    near_edge = np.zeros(cov.shape, bool)
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        g, d = np.roll(grp, (dy, dx), (0, 1)), np.roll(depth, (dy, dx), (0, 1))
        near_edge |= cov & (d < depth - .8) & (g != grp) & (grp != EYES) & (g != EYES)
    tt[near_edge] = np.maximum(tt[near_edge] - 2, 1)
    # a shadow line between neighbouring fingers and toes
    digit = np.zeros(cov.shape, int)
    for n in range(4):
        digit[own == f'finger{n}'] = n + 1
    for dy, dx in ((0, 1), (1, 0)):
        other = np.roll(digit, (dy, dx), (0, 1))
        tt[cov & (digit > 0) & (other > 0) & (digit != other)] = 1

    rgb = ramps[pal, tt]
    ink = c['border'] | (c['crease'] & (grp != EYES))
    rgb[cov & ink] = ramps[pal[cov & ink], 0]

    # ---- painted features, in head-local coordinates so they turn with the head
    q = c['loc'] / model['head_scale']
    x, y, z = q[..., 0], q[..., 1], q[..., 2]
    face = cov & (grp == FACE)
    ax = np.abs(x)
    mouth_y = -8.7 - .028 * ax ** 2 - .5 * np.maximum(0, 1 - ax / 2.5)
    mouth = face & (z > 8.5) & (ax < 6.8) & (np.abs(y - mouth_y) < .52)
    lip = face & (z > 8.5) & (ax < 5.6) & (y < mouth_y - .5) & (y > mouth_y - 1.7)
    rgb[lip & ~ink] = SKIN[np.clip(tt[lip & ~ink] + 1, 1, 5)]
    rgb[mouth] = SKIN[0]
    nostril = face & (z > 14.0) & (((ax - 2.3) / 1.15) ** 2 + ((y + 3.9) / .8) ** 2 < 1)
    rgb[nostril] = SKIN[0]

    e = cov & (grp == EYES) & (own == 'eye')
    if e.any():
        sg = np.sign(x)
        u = np.stack([sg * (x - sg * EYE_AT[0]) / EYE_R[0], (y - EYE_AT[1]) / EYE_R[1], (z - EYE_AT[2]) / EYE_R[2]], -1)
        u /= np.maximum(np.linalg.norm(u, axis=-1, keepdims=True), 1e-6)
        gaze = np.array([.10, -.02, 1.]); gaze /= np.linalg.norm(gaze)
        f = u @ gaze
        lid = .50 + .28 * u[..., 0]                         # lowered toward the nose: a level, wary stare
        open_ = e & (u[..., 1] < lid)
        rgb[e] = SKIN[1]
        rgb[open_] = EYEC['rim']
        rgb[open_ & (f > .52)] = EYEC['iris']
        rgb[open_ & (f > .90)] = EYEC['pupil']
        rgb[e & (u[..., 1] >= lid) & (u[..., 1] < lid + .3)] = EYEC['lid']
        # one catch light per eye
        for half in (e & (x < 0), e & (x > 0)):
            ys, xs = np.nonzero(half & open_ & (f > .90))
            if len(ys):
                k = np.lexsort((xs, ys))[0]
                rgb[ys[k], xs[k]] = EYEC['shine']
    return np.dstack([rgb, np.where(cov, 255, 0)]).astype(np.uint8)
