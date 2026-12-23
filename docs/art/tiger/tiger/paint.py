"""Spec -> sprite. Light is smoothed within each part and cut into five tones the Tortoise way; markings
are drawn from the skeleton so they stay on the body in every pose, and any surface can take any material
from the shared library."""
import numpy as np
from tortoise.paint import ramp, tones, flatten
from ape import engine
from ape import paint as AP
from ape.anatomy import unit

from . import anatomy as A, eyes
from .anatomy import LAYERS, SUPERNATURAL, EYE_AT, EYE_R, EYES, HEAD_SCALE
from .motion import STANCES, ANIMS, pose, stance as moving

OUTLINE = (20, 14, 16)
SIZE, PIVOT, SCALE = (464, 320), (232, 250), 1.66
FACINGS = {'down': 0, 'left': -90, 'right': 90, 'up': 180, 'battle': -28}
FRAMES = 6

# outline, five tones dark to light, sheen
COATS = {
    'bengal': ramp('32161a 662a19 99421d c75f26 e78b39 f7b355 f7b355'),
    'lion': ramp('33201c 684428 96683a bd8c52 ddb071 f2d399 f2d399'),
    'jaguar': ramp('2f1a12 6a3f18 9a6220 c48c30 e2b24c f4d476 f4d476'),
    'cougar': ramp('2e1f1c 5c4132 846047 a9815f c9a47e e3c6a2 e3c6a2'),
    'cheetah': ramp('33201a 6e4620 9e6c2c c8933e e6b85a f8da88 f8da88'),
    'amur': ramp('30180a 6b3a16 9c5e27 c9853c e5ab5e f5cf8a f5cf8a'),
    'vermilion': ramp('270604 5c100a 93200f c43516 e65a26 fa8b4a fa8b4a'),
    'golden': ramp('2b1a06 6d470c a87614 d8a624 f2cb45 ffe884 ffe884'),
    'white': ramp('23262f 626a7a 949dac c3cad4 e4e8ec fdfdf8 fdfdf8'),
    'snow': ramp('1c2742 56709c 85a2c6 b4cce2 dbe9f4 fbffff fbffff'),
    'black': ramp('07070b 15151d 23232e 353543 4a4a5c 656579 656579'),
    'maltese': ramp('0f1622 27354a 3b5069 55708a 7591a8 9db5c4 9db5c4'),
    'russet': ramp('1f0d08 46180d 6c2a14 92421f b4622f d28a4a d28a4a'),
    'jade': ramp('06211a 0f4636 186b4e 289468 4cbc85 8ce0ac 8ce0ac'),
    'azure': ramp('081230 122a62 1c4894 2e6cbc 4c96d8 86c4ee 86c4ee'),
    'violet': ramp('15092a 301456 4c2080 6c32a6 9150c6 bc80e2 bc80e2'),
}
BELLY = {
    'cream': ramp('362d2d 6c594c 9d8a70 ccb696 edd9b5 fdf1cf fdf1cf'),
    'white': ramp('2e3038 7e838e a9adb4 cfd0d0 ebeae4 ffffff ffffff'),
    'gold': ramp('2b1a06 7a5210 b08020 d8ac3c f0d266 fff0a8 fff0a8'),
    'smoke': ramp('101014 2c2c34 42424c 5c5c68 7a7a86 a0a0aa a0a0aa'),
}
STRIPES = {
    'ink': ramp('08080c 100e12 16141a 201b1c 2d2522 3d2f27 3d2f27'),
    'umber': ramp('1a0c06 24100a 3c1c0e 552a14 70391c 8c4c28 8c4c28'),
    'ash': ramp('1c202a 2c3140 41485a 565e72 6e778a 8a93a4 8a93a4'),
    'crimson': ramp('1c0306 36070c 5a0c14 82141c ac2026 d43a34 d43a34'),
    'gold': ramp('3a2404 6e4a08 a87810 d4a01c f4c838 ffee80 ffee80'),
    'azure': ramp('061028 0c2050 143880 2058b0 3c84d4 70b4ee 70b4ee'),
    'snow': ramp('303848 7c88a0 a6b2c6 ccd6e4 e8eef6 ffffff ffffff'),
}
PLAIN = dict(AP.PLAIN)
PLAIN.update(nose=ramp('2a1014 4a1c22 7a3038 a84a50 c86a6c e29088 e29088'), mouth=ramp('16040a 26060c 3c0a12 56101a 701824 8a2430 8a2430'),
             tongue=ramp('3a0c14 6e1c28 942c38 bc4450 da646a ee8c8c ee8c8c'), ivory=ramp('2c241c 8c7c60 bcab88 e0d4b0 f6eed2 ffffff ffffff'),
             paper=ramp('2a1c04 9a7410 c29a1c e4bc2c f8d848 fff288 fff288'), dark=ramp('08080a 101014 18181e 22222a 2e2e38 3c3c48 3c3c48'),
             tassel=ramp('22040a 560c14 82121a ac1c22 d0302a ec5a40 ec5a40'), blade=ramp('10141c 3c4656 647084 8e9cae bcc8d4 f0f6fc f0f6fc'))
EYE_COLOURS = {'amber': ((150, 92, 10), (255, 190, 30)), 'gold': ((176, 130, 8), (255, 226, 60)), 'green': ((40, 100, 30), (130, 220, 60)),
               'ice': ((40, 96, 150), (130, 220, 255)), 'copper': ((120, 40, 8), (240, 120, 36)), 'blind': ((150, 160, 170), (226, 232, 236))}
PATTERNS = ('tiger', 'bold', 'fine', 'double', 'rosettes', 'spots', 'clouded', 'plain')
STRIPED = ('tiger', 'bold', 'fine', 'double')
MANE_COLOURS = {
    'auto': None, 'tawny': ramp('2a150c 552c14 7c451c a26428 c28638 dcab55 dcab55'), 'umber': ramp('1c0e0a 35190e 512715 6e391c 8c4e26 ab6a36 ab6a36'),
    'black': ramp('0a080a 141014 1f191d 2c2427 3d3233 524442 524442'), 'russet': COATS['russet'], 'golden': COATS['golden'], 'white': COATS['white'],
    'vermilion': COATS['vermilion'], 'jade': COATS['jade'], 'azure': COATS['azure'], 'violet': COATS['violet'],
}
SLOTS = ('coat', 'belly', 'stripes', 'mane', 'claws', 'fangs', 'horns', 'eyes', 'trim', 'cloth', 'jewel', 'crystal', 'flame', 'wood', 'blade', 'cloud', 'orb', 'iron')
DEFAULTS = {'trim': 'gold', 'jewel': 'ruby', 'crystal': 'diamond'}


def universal():
    return AP.universal()


def spec(**kw):
    """A full layer selection; anything not named takes the layer's first choice."""
    s = {k: v[0] for k, v in LAYERS.items()}
    s.update(belly='cream', stripes='ink', cloth='red_cloth', mane_colour='auto', materials={}, stance='rest', anim=None, frame=0)
    s.update(A.NATURE[kw.get('species', 'tiger')])
    for k, v in kw.items():
        assert k in s, k
        if k in LAYERS:
            assert v in LAYERS[k], (k, v)
        s[k] = v
    assert s['coat'] in COATS and s['belly'] in BELLY and s['stripes'] in STRIPES and s['pattern'] in PATTERNS and s['stance'] in STANCES and s['mane_colour'] in MANE_COLOURS, s
    for k, v in s['materials'].items():
        assert k in SLOTS and (v in universal() or v in PLAIN), (k, v)
    return s


NATURAL_COATS = {'tiger': ('bengal', 'bengal', 'amur', 'white', 'golden'), 'lion': ('lion', 'lion', 'golden', 'white', 'cougar'),
                 'jaguar': ('jaguar', 'jaguar', 'black', 'golden'), 'cougar': ('cougar', 'cougar', 'russet', 'maltese'),
                 'cheetah': ('cheetah', 'cheetah', 'golden', 'snow')}
# markings over a material: its own deep cut, or one clean contrasting colour
SPIRIT_MARKS = ('ink', 'ink', 'ink', 'gold', 'snow', 'crimson', 'azure')
SPIRIT_EYES = ('gold', 'ice', 'ruby', 'sapphire', 'topaz', 'amethyst')


def roll(rng, supernatural=False, species=None):
    """A random great cat. A natural roll is a believable animal in its own colours with a little gear.
    A spirit roll keeps one accent colour and at most three strange features, so it stays readable."""
    pick = lambda seq: seq[int(rng.integers(len(seq)))]
    sp = species or pick(list(A.NATURE))
    kw = dict(A.NATURE[sp], species=sp)
    kw.update(coat=pick(NATURAL_COATS[sp]), build=pick(['bengal', 'bengal', 'siberian', 'war_beast', 'lithe', 'old_master']),
              stance=pick(list(STANCES)))
    if kw['coat'] == 'black':
        kw['belly'] = 'smoke'
    if sp == 'lion' and rng.random() < .7:
        kw.update(mane=pick(['lion', 'lion', 'king']), mane_colour=pick(['auto', 'auto', 'umber', 'black', 'tawny']))
    elif sp == 'lion':
        kw['mane'] = 'none'
    for layer, chance in (('neck', .3), ('back', .2), ('guards', .15), ('marks', .2)):
        if rng.random() < chance:
            kw[layer] = pick(LAYERS[layer][1:])
    kw['cloth'] = pick(['red_cloth', 'blue_cloth', 'gold_cloth', 'green_cloth', 'saffron', 'black_cloth'])
    if supernatural:
        kw.update(materials={'coat': pick(universal())}, stripes=pick(SPIRIT_MARKS), eyes=pick(SPIRIT_EYES), eye_style=pick(['slit', 'slit', 'glow', *eyes.SPIRIT]), mane_colour='auto',
                  pattern=pick([p for p in PATTERNS if p != 'plain']))
        for part in rng.permutation(['body', 'legs', 'skull', 'ears', 'ruff'])[:int(rng.integers(3))]:
            kw[str(part)] = pick(LAYERS[str(part)])
        kw['mane'] = pick(['lion', 'king', 'flowing', 'curls']) if sp == 'lion' or rng.random() < .25 else 'none'
        for layer in rng.permutation(['horns', 'back', 'aura', 'tail', 'brow'])[:int(rng.integers(1, 3))]:
            kw[str(layer)] = pick(sorted(SUPERNATURAL[str(layer)]))
    return spec(**kw)


NATURE_PATTERN = {k: v['pattern'] for k, v in A.NATURE.items()}


def model_of(s):
    st = moving(s['anim'], s.get('frame', 0)) if s['anim'] else pose(**STANCES[s['stance']])
    if not s['anim']:
        st['wag'] = 2 * np.pi * s['frame'] / FRAMES
    return A.build(s, st)


# ------------------------------------------------------------------ markings
def along(P, line):
    """Arc length and angle of each point about a poly-line."""
    best = np.full(len(P), np.inf)
    u, ang, arc = np.zeros(len(P)), np.zeros(len(P)), 0.0
    for a, b in zip(line, line[1:]):
        d = b - a
        ln = np.linalg.norm(d)
        ax = d / ln
        q = P - a
        t = np.clip(q @ ax, 0, ln)
        off = q - t[:, None] * ax
        dist = (off * off).sum(1)
        m = dist < best
        ref = np.array((0.0, 1.0, 0.0)) if abs(ax[1]) < .8 else np.array((0.0, 0.0, 1.0))
        upv = unit(ref - ax * (ref @ ax))
        side = np.cross(upv, ax)
        u[m] = arc + t[m]
        ang[m] = np.arctan2(off[m] @ side, off[m] @ upv)
        best[m] = dist[m]
        arc += ln
    return u, ang, arc


def hashed(P, cell, seed=0):
    """Scattered spots: distance to the jittered centre of each cell, and a value per cell."""
    q = P / cell
    base = np.floor(q)
    best = np.full(len(P), 9.0)
    val = np.zeros(len(P))
    for off in np.ndindex(3, 3, 3):
        c = base + np.array(off) - 1
        h = np.modf(np.abs(np.sin(c @ np.array((127.1, 311.7, 74.7)) + seed) * 43758.5453))[0]
        jit = np.stack([h, np.modf(h * 17.0)[0], np.modf(h * 131.0)[0]], 1)
        d = np.linalg.norm(q - (c + .2 + .6 * jit), axis=1)
        m = d < best
        best[m], val[m] = d[m], h[m]
    return best * cell, val


def body_stripes(u, th, pattern):
    """Tiger stripes down a flank: u runs along the spine, th is 0 on the back and +-pi under the belly."""
    a = np.abs(th)
    width = {'tiger': 1.0, 'bold': 1.55, 'fine': .6, 'double': .55}.get(pattern, 1.0)
    out = np.zeros(len(u), bool)
    centres = (4, 14, 24, 34, 43.5, 53.5, 63, 72, 81) if pattern != 'fine' else np.arange(2, 86, 6.2)
    for j, c in enumerate(centres):
        side = np.sign(th) if j % 3 else 1.0
        ph = j * 2.4 + .8 * (side > 0)
        drift = 2.6 * np.sin(a * 2.1 + ph) + 1.1 * np.sin(a * 5.3 - ph) + 3.2 * (a - .9) * (-1 if j < 4 else .4)
        reach = 2.15 + .35 * np.sin(ph * 1.7)
        taper = np.clip((reach - a) / 1.1, 0, 1)
        half = (1.6 + .5 * np.sin(ph)) * width * (taper ** .7) * (1 + .22 * np.sin(a * 7 + ph))
        d = u - c - drift
        out |= (np.abs(d) < half) & (a < reach)
        if pattern == 'double':
            out |= (np.abs(d - 3.8) < half * .8) & (a < reach - .2)
        elif j % 2:                                                       # a fork or a broken partner
            out |= (np.abs(d - 4.6 + 2.8 * (a - 1.0)) < half * .5 * taper) & (a > .7) & (a < reach - .3)
    out |= (a < .09) & (np.sin(u * .5) > .1)                              # the dark line down the spine
    return out


def limb_bands(u, ang, length, pattern, seed):
    step = 7.6 if pattern != 'fine' else 5.4
    half = {'tiger': 1.5, 'bold': 2.1, 'fine': .9, 'double': 1.0}.get(pattern, 1.5)
    v = u + 1.9 * np.sin(ang * 2 + seed) + .9 * np.sin(u * .4 + seed)
    band = np.abs(np.mod(v, step) - step / 2) < half * (.45 + .55 * np.clip(np.cos(ang - 2.6) + 1, 0, 1))
    if pattern == 'double':
        band |= np.abs(np.mod(v + 3.0, step) - step / 2) < half * .6
    return band & (u > 4) & (u < length - 5)


def face_marks(x, y, z, pattern, forehead=True):
    """Stripes on the head, in head units. Returns (dark, pale)."""
    ax = np.abs(x)
    pale = np.zeros(len(x), bool)
    pale |= (((ax - 5.0) / 2.2) ** 2 + ((y - 5.4 - .18 * ax) / 1.0) ** 2 < 1) & (z > 3)          # white brow spots
    pale |= (((ax - 5.3) / 3.8) ** 2 + ((y - 1.0) / 3.5) ** 2 < 1) & (z > 5)                     # eye rims
    pale |= (ax > 5.0) & (y < -3.4 + .25 * (ax - 5)) & (z > -3)                                  # cheeks
    dark = np.zeros(len(x), bool)
    if pattern == 'plain':
        dark |= (ax < 1.0 + .25 * np.maximum(0, 4 - y)) & (y < 2) & (y > -1.5) & (z > 11) & False
        return dark, pale
    fat = 1.35 if pattern == 'bold' else .75 if pattern == 'fine' else 1.0
    if pattern in ('rosettes', 'spots', 'clouded'):
        d, _ = hashed(np.stack([ax, y, z], 1), 5.0 if pattern != 'spots' else 3.8, 3)
        return (d < 1.25) & ((y > 4.4) | (ax > 8)), pale
    for x0, x1, y0, slope in ((6.0, 12.5, .2, .34), (6.6, 12.5, -3.0, .12), (7.6, 12.0, -6.0, -.1)):      # cheek slashes
        t = np.clip((ax - x0) / (x1 - x0), 0, 1)
        dark |= (ax > x0) & (np.abs(y - y0 - slope * (ax - x0) - .5 * np.sin(ax)) < (.25 + .85 * t) * fat)
    if forehead:                                                                   # bars across the brow, a line between
        for y0, reach, bend in ((7.6, 3.6, .10), (10.0, 4.8, -.12), (12.2, 3.0, 0)):
            dark |= (z > 0) & (ax < reach) & (np.abs(y - y0 - bend * ax - .4 * np.sin(ax * 1.7)) < .75 * fat * (1.15 - ax / (reach * 1.6)))
        dark |= (ax < .55) & (y > 6.4) & (y < 12.4) & (z > 0)
    for x0, y0 in ((8.4, 7.0), (6.0, 9.6)):
        dark |= (np.abs(ax - x0 + .45 * (y - y0)) < .8 * fat) & (np.abs(y - y0) < 2.6) & (z > -2)
    dark |= (np.abs(ax - 1.5 - .5 * np.maximum(0, -z)) < .7 * fat) & (z < -1) & (y > 3)          # back of the skull
    dark |= (np.abs(np.mod(z + .25 * ax, 5.2) - 2.6) < .75 * fat) & (z < 0) & (y > 0) & (ax > 3)
    return dark, pale


KING = (  # 王 on a 9 x 9 grid
    '#########', '....#....', '....#....', '.#######.', '....#....', '....#....', '#########')


def brand_king(x, y, z):
    col = np.round(x / .95).astype(int) + 4
    row = np.round((9.4 - y) / .9).astype(int)
    ok = (col >= 0) & (col < 9) & (row >= 0) & (row < 7) & (z > 4)
    grid = np.array([[ch == '#' for ch in line] for line in KING])
    out = np.zeros(x.shape, bool)
    out[ok] = grid[row[ok], col[ok]]
    return out


# ------------------------------------------------------------------ render
def render(s=None, facing='battle'):
    s = s or spec()
    model = model_of(s)
    st = model['stance']
    mats = s['materials']
    if 'coat' in mats and mats['coat'] not in PLAIN:
        for p, own in zip(model['prims'], model['owner']):
            if own in ('fur', 'ruff'):
                p['pamp'] *= .35
    # the marcher walks every group id up to the largest, so pack them together and map back after
    groups = np.unique([p['grp'] for p in model['prims']])
    packed = [dict(p, grp=int(np.searchsorted(groups, p['grp']))) for p in model['prims']]
    c = engine.capture(packed, FACINGS[facing], SIZE, PIVOT, SCALE)
    c['grp'] = np.where(c['grp'] >= 0, groups[np.clip(c['grp'], 0, len(groups) - 1)], -1)
    c['frame'] = s['frame']
    cov, cam = c['cov'], c['cam']
    names = np.array(model['owner'] + [''])
    pid = np.clip(c['pid'], -1, len(names) - 1)
    own = np.where(cov, names[pid], '')
    grp = c['grp']
    fur = np.isin(own, ('fur', 'ruff', 'mane', 'muzzle', 'jaw', 'ear'))

    ys, xs = np.mgrid[0:SIZE[1], 0:SIZE[0]]
    hp = (((xs + .5 - cam.pivot[0]) / SCALE)[..., None] * cam.right + ((cam.pivot[1] - ys - .5) / SCALE)[..., None] * cam.up
          + (np.where(cov, c['depth'], 0) - 400.0)[..., None] * cam.fwd)

    soft = flatten(c['light'], grp * 8 + fur, cov)
    light = np.where(fur, .55 * c['light'] + .45 * soft, soft)
    light = (light - .5) * 1.55 + .39 - .25 * c['ao']
    tt = np.clip(tones(light), 1, 5)

    depth = np.where(cov, c['depth'], 1e9)
    near_edge = np.zeros(cov.shape, bool)
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        g, d = np.roll(grp, (dy, dx), (0, 1)), np.roll(depth, (dy, dx), (0, 1))
        near_edge |= cov & (d < depth - .8) & (g != grp) & (grp != EYES) & (g != EYES)
    tt[near_edge] = np.maximum(tt[near_edge] - 2, 1)
    digit = np.zeros(cov.shape, int)
    for n in range(4):
        digit[own == f'toe{n}'] = n + 1
    for dy, dx in ((0, 1), (1, 0)):
        other = np.roll(digit, (dy, dx), (0, 1))
        tt[cov & (digit > 0) & (other > 0) & (digit != other)] = 1

    ink = c['border'] | (c['crease'] & (grp != EYES))
    rgb = np.zeros((*cov.shape, 3), np.uint8)
    head = model['head']
    q = (hp - head.c) @ head.R / model['head_scale']
    mdz, mw, md = model['muzzle']
    hx, hy, hz = q[..., 0], q[..., 1], q[..., 2]

    # ---- which surface is which
    toes = np.isin(own, ('toe0', 'toe1', 'toe2', 'toe3'))
    pelt = np.isin(own, ('fur', 'ruff', 'ear', 'muzzle', 'jaw')) | toes
    onhead = pelt & np.isin(grp, (A.HEAD, A.FACE, A.EAR, A.JAW))
    pale = np.zeros(cov.shape, bool)
    dark = np.zeros(cov.shape, bool)
    pattern = s['pattern']

    body = pelt & (grp == A.TORSO)
    tailm = pelt & np.isin(grp, (A.TAIL, A.TAIL2))
    limb_masks = []
    for (kind, i), (j0, j1, j2, foot) in st['limbs'].items():
        g = (A.FORE, A.FPAW) if kind == 'f' else (A.HIND, A.HPAW)
        m = pelt & ((grp == g[0][i]) | (grp == g[1][i]))
        limb_masks.append((m, [j0, j1, j2, foot], kind, i))

    if body.any():
        P = hp[body]
        spine = [st['head'] + np.array((0, -2, -6.0)), st['neck'], st['chest'], st['belly'], st['pelvis'], st['pelvis'] + np.array((0, -3, -16.0))]
        u, _, _ = along(P, spine)
        zz = np.clip(P[:, 2], st['pelvis'][2], st['neck'][2])
        cy = np.interp(zz, [st['pelvis'][2], st['belly'][2], st['chest'][2], st['neck'][2]], [st['pelvis'][1], st['belly'][1], st['chest'][1], st['neck'][1]])
        th = np.arctan2(P[:, 0], P[:, 1] - cy)
        under = (np.abs(th) > 2.25 + .14 * np.sin(u * .7) + .1 * np.sin(u * 1.9)) | ((P[:, 2] > st['chest'][2] + 9) & (P[:, 1] < st['chest'][1] + 2 - .4 * np.abs(P[:, 0])))
        pale[body] = under
        if pattern in STRIPED:
            dark[body] = body_stripes(u, th, pattern) & ~under
    for m, joints, kind, i in limb_masks:
        if not m.any():
            continue
        P = hp[m]
        u, ang, length = along(P, joints)
        inward = ((P[:, 0] - joints[1][0]) * (1 if i == 0 else -1) > (3.8 if kind == 'f' else 5.6)) & (P[:, 1] > 8)
        pale[m] |= inward
        if pattern in STRIPED:
            dark[m] = limb_bands(u, ang, length, pattern, i * 2.1 + (kind == 'h')) & ~inward
    for m, line in ((pelt & (grp == A.TAIL), st['tail_line']), (pelt & (grp == A.TAIL2), st.get('tail_extra'))):
        if line is None or not m.any():
            continue
        u, ang, length = along(hp[m], line)
        if pattern == 'plain':
            dark[m] = u > length - (9 if s['tail'] in ('tufted', 'thick') else 0)
        elif pattern in ('spots', 'rosettes'):
            d, _ = hashed(hp[m], 4.6, 7)
            dark[m] = ((d < 1.7) & (u < length * .66)) | ((u >= length * .66) & (np.abs(np.mod(u, 8.0) - 4.0) < 1.8)) | (u > length - 6)
        else:
            dark[m] = (np.abs(np.mod(u + 1.2 * np.sin(ang * 2), 8.4) - 4.2) < (2.2 if pattern == 'bold' else 1.6)) & (u > 8) | (u > length - 6)
    if pattern in ('rosettes', 'spots', 'clouded'):
        area = (pelt & ~onhead & ~tailm) & ~pale
        if area.any():
            P = hp[area] - st['belly']
            if pattern == 'rosettes':
                d, v = hashed(P, 10.0, 11)
                broken = np.sin(np.arctan2(P[:, 1], P[:, 2]) * 9 + v * 40) > -.55
                dark[area] = (d > 2.0) & (d < 3.7) & broken
                accent = np.zeros(cov.shape, bool)
                accent[area] = d <= 2.0
                tt[accent] = np.maximum(tt[accent] - 1, 1)
            elif pattern == 'spots':
                d, v = hashed(P, 5.6, 23)
                dark[area] = d < 1.25 + .7 * v
            else:
                d, v = hashed(P, 17.0, 5)
                wob = d + 1.4 * np.sin(P[:, 1] * .5) + 1.1 * np.sin(P[:, 2] * .7)
                dark[area] = (wob > 5.6) & (wob < 8.0) & (P[:, 2] * .3 + v * 10 < 30)
                accent = np.zeros(cov.shape, bool)
                accent[area] = wob <= 5.6
                tt[accent] = np.maximum(tt[accent] - 1, 1)
    if onhead.any():
        d, p = face_marks(hx[onhead], hy[onhead], hz[onhead], pattern, s['marks'] != 'king' and s['brow'] == 'none')
        pale[onhead] = p
        dark[onhead] = d
        pale |= pelt & np.isin(own, ('muzzle', 'jaw'))
        dark &= ~np.isin(own, ('muzzle', 'jaw'))
    ruffish = own == 'ruff'
    pale |= ruffish & (hy < 2)
    face_pix = onhead & ~np.isin(own, ('muzzle',))
    if s['skull'] == 'cheetah':                        # tear lines, eye to mouth
        t = np.clip((1.0 - hy) / 8.0, 0, 1)
        dark |= onhead & (np.abs(np.abs(hx) - (3.2 + 2.4 * t ** 1.6)) < .95) & (hy < 1.0) & (hy > -7.0) & (hz > 6)
    if s['skull'] == 'cougar':                                                # dark bars beside a white mouth
        dark |= (own == 'muzzle') & (((np.abs(hx) - 5.0) / 1.6) ** 2 + ((hy + 4.0) / 2.4) ** 2 < 1)
    ear_back = (own == 'ear') & ((c['normal'] @ head.R[:, 2]) < .1)
    dark |= ear_back
    pale &= ~dark

    edge_of = {}

    def put(mask, r):
        rgb[mask] = r[tt[mask]]
        rgb[mask & ink] = r[0]

    def surface(mask, slot, plain):
        """A slot in its own ramp, or cut from any universal material."""
        if not mask.any():
            return
        name = mats.get(slot) or DEFAULTS.get(slot)
        if name is None:
            put(mask, plain)
        elif name in PLAIN:
            put(mask, PLAIN[name])
        else:
            where = c['loc']
            if name in ('living_flame', 'fire', 'living_magma'):
                beat = 2 * np.pi * s['frame'] / (ANIMS[s['anim']][0] if s['anim'] else FRAMES)
                where = hp + np.array((0.0, 2.6 * np.cos(beat), 2.6 * np.sin(beat)))
            rgb[mask] = AP.shared(name, c, mask, tt, where, c['normal'])
            cut = AP.eye_ramp(name)
            rgb[mask & ink] = np.asarray(cut[1], np.uint8)

    coat = COATS[s['coat']]
    belly_r = BELLY[s['belly']]
    hide, under, marked = pelt & ~pale & ~dark, pelt & pale, pelt & dark
    surface(hide, 'coat', coat)
    body = mats.get('coat')
    if body is None or body in PLAIN:
        surface(under, 'belly', belly_r)
        surface(marked, 'stripes', STRIPES[s['stripes']])
    else:
        # A material covers the whole animal; the pattern stays a pattern on it. Pale fur is the same
        # material a step brighter, and the markings are either their own material or colour, or ('ink')
        # the same material cut deep, so a ruby cat keeps its facets inside its stripes.
        lit = np.where(under, np.minimum(tt + 1, 5), tt)
        if mats.get('belly'):
            surface(under, 'belly', belly_r)
        else:
            tt, keep = lit, tt
            surface(under, 'coat', coat)
            rgb[under & ~ink] = (rgb[under & ~ink] * .72 + 255 * .28).astype(np.uint8)
            tt = keep
        if mats.get('stripes') or s['stripes'] != 'ink':
            surface(marked, 'stripes', STRIPES[s['stripes']])
        else:
            surface(marked, 'coat', coat)
            rgb[marked] = (rgb[marked] * .36).astype(np.uint8)
    mane_r = MANE_COLOURS[s['mane_colour']]
    if mane_r is None:
        mane_r = belly_r if s['mane'] == 'sage' else MANE_COLOURS['tawny'] if s['coat'] in ('lion', 'cougar', 'jaguar', 'cheetah') else COATS['russet' if s['coat'] in ('bengal', 'amur', 'golden', 'vermilion') else s['coat']]
    maned = own == 'mane'
    lift = maned & (np.sin(hp[..., 0] * .75 + 2.2 * np.sin(hp[..., 1] * .21)) > .45) & (tt < 5)     # streaks in the hair
    tt[lift] += 1
    if mats.get('coat') and not mats.get('mane') and s['mane_colour'] == 'auto':
        surface(maned, 'coat', coat)
    else:
        surface(maned, 'mane', mane_r)
    surface(own == 'claw', 'claws', PLAIN['claw'])
    surface(own == 'ivory', 'fangs', PLAIN['ivory'])
    surface(own == 'horn', 'horns', PLAIN['horn'])
    surface(own == 'trim', 'trim', PLAIN['gold_cloth'])
    surface(own == 'jewel', 'jewel', PLAIN['red_cloth'])
    surface(own == 'crystal', 'crystal', PLAIN['cloud'])
    surface(own == 'wood', 'wood', PLAIN['wood'])
    surface(own == 'blade', 'blade', PLAIN['blade'])
    surface(own == 'cloud', 'cloud', PLAIN['cloud'])
    surface(own == 'orb', 'orb', PLAIN['spirit'])
    surface(own == 'iron', 'iron', PLAIN['iron'])
    surface(own == 'crust', 'iron', PLAIN['iron'])             # the rock the Ape's crystals break out of
    surface(np.isin(own, ('cloth', 'banner')), 'cloth', PLAIN[s['cloth']])
    for name in ('wrap', 'paper', 'tassel', 'dark', 'nose', 'mouth', 'tongue'):
        put(own == name, PLAIN['white_cloth' if name == 'wrap' else name])
    put(own == 'ear_in', ramp('2a1014 2a1014 4a1c22 7a3038 a05a5c bc8078 bc8078'))
    paper = own == 'paper'
    rgb[paper & (np.abs(hx) < .8) & (np.mod(hy, 3.0) < 1.4) & ~ink] = (172, 24, 20)

    flame = own == 'flame'
    if flame.any():
        if mats.get('flame'):
            surface(flame, 'flame', None)
        else:
            top = st['hump'][1]
            beat = model['phase']
            rise = hp[..., 1] - top + 4.0 * np.sin(hp[..., 2] * .34 - beat) + 2.0 * np.sin(hp[..., 0] * .9 + beat)
            rgb[flame] = (178, 36, 12)
            rgb[flame & (rise < 30)] = (232, 90, 20)
            rgb[flame & (rise < 20)] = (246, 140, 28)
            rgb[flame & (rise < 11)] = (255, 200, 56)
            rgb[flame & (rise < 3)] = (255, 240, 160)
            rgb[flame & ink] = (120, 26, 10)

    if mats.get('coat') == 'living_bone':                     # the hide sinks, as it does on the Ape, so the ribs read
        hide_of = np.isin(own, ('fur', 'ruff', 'mane', 'muzzle', 'jaw', 'ear')) & ~ink
        rgb[hide_of] = (rgb[hide_of] * (.66, .62, .60)).astype(np.uint8)

    # ---- material effects, coloured exactly as on the Ape
    for name, colours in AP.FX.items():
        m = own == name
        if not m.any():
            continue
        if name in AP.GLOWING:                                # light of its own: no shadow side, no black outline
            rgb[m] = colours[np.clip(tt + 1, 2, 5)[m]]
            rgb[m & ink] = colours[1]
        else:
            put(m, colours)

    # ---- one black line round the whole animal, whatever it is made of; only things that give off light go without
    rgb[c['border'] & cov & ~np.isin(own, ('flame', *AP.GLOWING))] = OUTLINE

    # ---- face: nose, mouth line, whisker spots, eyes, marks
    skin = onhead & np.isin(own, ('muzzle', 'jaw'))
    line = (coat[0] if s['coat'] != 'black' else belly_r[0])
    split = skin & (np.abs(hx) < .5) & (hy < -3.2) & (hy > -6.0) & (hz > 13)
    lip = skin & (own == 'muzzle') & (np.abs(hy + 6.9 - .55 * np.sin(np.clip(np.abs(hx) / 5.6, 0, 1) * np.pi)) < .55) & (hz > 9) & (np.abs(hx) < 6.4)
    spots = skin & (own == 'muzzle') & (hz > 12) & (np.abs(hx) > 2.2)
    for dy, dx0 in ((-3.9, 2.6), (-3.8, 4.8), (-5.4, 3.5), (-5.3, 5.8)):
        spots_at = spots & ((np.abs(np.abs(hx) - dx0) < .48) & (np.abs(hy - dy) < .48))
        rgb[spots_at] = line
    rgb[split | (lip & (st['gape'] < 6))] = line

    gem = mats.get('eyes') or (s['eyes'] if s['eyes'] in A.EYES_SPIRIT else None)
    cut = AP.eye_ramp(gem) if gem else None
    if gem:
        deep, iris = (tuple(int(v) for v in cut[i]) for i in (2, 4))
    else:
        deep, iris = EYE_COLOURS[s['eyes']]
    e = cov & (own == 'eye')
    if e.any():
        sg = np.sign(hx)
        big = model['eye_size']
        u = (hx - sg * EYE_AT[0]) * sg / (EYE_R[0] * big)
        v = (hy - EYE_AT[1]) / (EYE_R[1] * big)
        shut = st['blink'] > .5
        lit = eyes.shade(rgb, e, s['eye_style'], u, v, deep, iris, cut, c['light'], shut,
                         blind=s['eyes'] == 'blind' and not gem)
        # skin right round the eye goes dark too, so the eye reads on any coat
        rim = face_pix & cov & (own != 'eye') & (np.roll(e, 1, 0) | np.roll(e, -1, 0) | np.roll(e, 1, 1) | np.roll(e, -1, 1))
        rgb[rim] = (36, 20, 16)
        if shut:
            rgb[e & (np.abs(v - .22 * u + .1) < .2)] = (90, 46, 26)
        else:
            for half in (hx < 0, hx > 0):
                yy, xx = np.nonzero(lit & half)
                if len(yy):
                    k = np.lexsort((xx, yy))[0]
                    rgb[yy[k], xx[k]] = (255, 250, 222)
    brow_eye = own == 'third_eye'
    rgb[brow_eye] = iris
    rgb[brow_eye & (np.abs(hx) < .55) & (np.abs(hy - 6.6) < 2.0)] = (16, 8, 8)
    rgb[brow_eye & ink] = (22, 10, 8)

    mark = s['marks']
    face = pelt & onhead
    if mark == 'king':
        brand = brand_king(hx, hy, hz) & face
        ramp_k = PLAIN['gold_cloth'] if s['stripes'] == 'ink' and s['coat'] in ('black', 'maltese', 'azure', 'violet') else STRIPES[s['stripes']]
        halo = brand_king(hx, hy - .9, hz) | brand_king(hx - .9, hy, hz) | brand_king(hx + .9, hy, hz) | brand_king(hx, hy + .9, hz)
        rgb[face & halo & ~brand & ~ink] = coat[np.clip(tt + 1, 1, 5)][face & halo & ~brand & ~ink]
        surface(brand, 'stripes', ramp_k)
    elif mark == 'scar':
        slash = (face | e) & (np.abs(hx - (5.4 + .34 * hy)) < .6) & (hy > -5) & (hy < 9) & (hz > 6)
        rgb[slash] = (240, 180, 168)
    elif mark == 'war_paint':
        daub = face & (np.abs(hx) > 4) & (hz > 4) & ((np.abs(hy + 2.2 + .3 * np.abs(hx) - 1.6) < .8) | (np.abs(hx) < .9) & (hy > 2))
        rgb[daub & ~ink] = (200, 40, 28)
    elif mark == 'ink_seal':
        m = np.zeros(cov.shape, bool)
        for key, (j0, j1, j2, foot) in st['limbs'].items():
            if key[0] == 'f':
                d = hp - (j0 + (j1 - j0) * .25)
                r = np.sqrt((d[..., 1] ** 2) + d[..., 2] ** 2)
                m |= pelt & (grp == A.FORE[key[1]]) & (((r > 4.0) & (r < 5.4)) | ((np.abs(d[..., 1]) < .8) & (r < 4)) | ((np.abs(d[..., 2]) < .8) & (r < 4)))
        rgb[m & ~ink] = (184, 34, 30)

    # ---- whiskers, claw trails and roar rings are drawn lines, one pixel wide
    alpha = np.where(cov, 255, 0)
    zbuf = np.where(cov, c['depth'], 1e9)

    def screen(p):
        at = cam.to_cam(p)
        return np.array((PIVOT[0] + at[0] * SCALE, PIVOT[1] - at[1] * SCALE)), (p @ cam.fwd) + 400.0

    def stroke(pts, colour, width=1, bias=2.5, a=255):
        for p0, p1 in zip(pts, pts[1:]):
            s0, d0 = screen(p0)
            s1, d1 = screen(p1)
            n = int(np.abs(s1 - s0).max() * 1.5) + 1
            for t in np.linspace(0, 1, n):
                x, y = (s0 + (s1 - s0) * t).astype(int)
                for w in range(width):
                    yy = y + w
                    if 0 <= x < SIZE[0] and 0 <= yy < SIZE[1] and d0 + (d1 - d0) * t < zbuf[yy, x] + bias:
                        rgb[yy, x] = colour
                        alpha[yy, x] = max(alpha[yy, x], a)

    hpt = lambda p: head.at((np.array(p, float) + (0, 0, mdz if p[2] > 12 else 0)) * model['head_scale'])
    for x in (-1, 1):
        for y0, end in ((-3.8, (15, -1.6, 9.6)), (-5.0, (16, -6.0, 9.0)), (-6.0, (13.5, -10.5, 10.0))):
            a, b = np.array((x * 5.6, y0, 14.2)), np.array((x * end[0], end[1], end[2]))
            mid = (a + b) / 2 + np.array((0, 1.4, 1.6))
            stroke([hpt(a), hpt(mid), hpt(b)], (226, 216, 196))
    if st['slash'] > 0:
        foot = st['limbs'][('f', 1)][3]
        for k, dx in enumerate((-4.5, 0, 4.5)):
            pts = [foot + np.array((dx + 34 * t * t, 2 + 40 * t * st['slash'], 6 - 26 * t * t)) for t in np.linspace(0, 1, 9)]
            stroke(pts[:5], (255, 252, 232), width=2, bias=14)
            stroke(pts[4:], (250, 196, 96), bias=14)
    if st['roar'] > .2:
        mouth = hpt((0, -8, 16))
        fwd = head.R[:, 2]
        side, upv = head.R[:, 0], head.R[:, 1]
        for k, (dist, r) in enumerate(((9, 9), (17, 15), (26, 21))):
            for a0 in (-2.3, -.85, .55, 1.95):
                pts = [mouth + fwd * (dist + 3 * (s['frame'] % 2)) + (side * np.sin(t) + upv * np.cos(t)) * r for t in np.linspace(a0, a0 + .75, 6)]
                stroke(pts, (255, 236, 190) if k < 2 else (230, 180, 120), bias=40, a=int(255 * st['roar']))
    # ---- mist and living darkness drift round the cat as soft ribbons, as on the Ape
    for name in ('fx_mist', 'fx_shadow'):
        blobs = [v for v in model['veils'] if v[0] == name]
        if not blobs:
            continue
        ys2, xs2 = np.mgrid[0:SIZE[1], 0:SIZE[0]] + .5
        thick = np.zeros(cov.shape)
        behind_of = np.where(cov, c['depth'], 1e9)
        for n, (_, q, wide, tall) in enumerate(blobs):
            (sx, sy), z = screen(q)
            dx, dy = (xs2 - sx) / (wide * SCALE), (ys2 - sy) / (tall * SCALE)
            dy = dy + .35 * np.sin(dx * 2.4 + n - model['phase'])
            thick += np.where(behind_of > z - 4, np.exp(-(dx * dx + dy * dy) * 1.4), 0)
        a = np.round(np.minimum(1 - np.exp(-thick * 1.1), .9 if name == 'fx_shadow' else .75) * 6) / 6
        m = a > .1
        col = AP.FX[name][np.clip(np.round(2 + a * 3).astype(int), 1, 5)]
        over = m & cov
        rgb[over] = (rgb[over] * (1 - a[over][:, None]) + col[over] * a[over][:, None]).astype(np.uint8)
        rgb[m & ~cov] = col[m & ~cov]
        alpha = np.where(m & ~cov, np.maximum(alpha, (a * 255).astype(int)), alpha)
    return np.dstack([rgb, alpha]).astype(np.uint8)
