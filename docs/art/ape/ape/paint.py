"""Spec -> sprite. Light is smoothed within each part and cut into five tones the Tortoise way, then
each surface takes a natural pigment or any material from the shared (Mantis) library."""
import os, sys

import numpy as np
from tortoise.paint import ramp, tones, flatten

from . import engine
from .anatomy import EYE_AT, EYE_R, FACE, EYES, LAYERS, SUPERNATURAL, build

MANTIS = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'mantis', 'restored'))
if MANTIS not in sys.path:
    sys.path.insert(0, MANTIS)
from mantis import materials as M  # noqa: E402
_TOOLS = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', '..', 'tools', 'monster_builder'))
sys.path.append(_TOOLS)
from shared_materials import ruby as RUBY  # noqa: E402  (the approved, universal Ruby)
import mantis_material_gallery as G  # noqa: E402

SIZE, PIVOT, SCALE = (320, 304), (160, 240), 1.66
FACINGS = {'down': 0, 'left': -90, 'right': 90, 'up': 180, 'battle': -25}
# outline, five tones dark to light, sheen
COATS = {
    'umber': ramp('1a1311 2c201b 432f24 5d422f 7b593d 9d774f 9d774f'),
    'black': ramp('101114 1c1e24 2a2d35 3a3f49 4f5560 69707b 69707b'),
    'russet': ramp('1f100d 3d1c14 5e2b1b 823e22 a5562c c4743a c4743a'),
    'grey': ramp('1b1c1b 34352f 4f5047 6d6e61 8d8e7d aead99 aead99'),
    'golden': ramp('231709 4a300f 744c14 9e6c1c c48f2a e2b54a e2b54a'),
    'white': ramp('2a2a30 5d5e66 85868a aaaaa6 cbc9be e9e6d8 e9e6d8'),
    'crimson': ramp('22080c 46101a 6c1a26 942833 b83c42 da5c58 da5c58'),
    'azure': ramp('0a1524 152c48 204670 2f6496 4a86b8 74aed2 74aed2'),
    'moss': ramp('11170f 232f1c 37492a 4e6638 6c8649 92aa62 92aa62'),
    'violet': ramp('160f22 2c1f42 443064 5e4588 7c60aa a284c8 a284c8'),
}
SILVER_SADDLE = ramp('1b1c20 3a3d46 595e69 7b818c 9fa4ac c3c6c9 c3c6c9')
SKINS = {
    'slate': ramp('1c1716 332a27 4a3d37 645249 80695c 9c8371 9c8371'),
    'black': ramp('0f0e10 1c1b1f 2a282d 3a373c 4d494d 635e60 635e60'),
    'tan': ramp('25160f 4a2c1e 6e442d 93603f b57f55 d29f72 d29f72'),
    'pink': ramp('281719 512c2d 7a4543 a0625a c08173 dba393 dba393'),
    'blue': ramp('111a24 1f3447 2f4f68 436c88 5e8ca6 83afc2 83afc2'),
    'red': ramp('230a0a 4d1210 741c17 9c2b20 c0432f de6a49 de6a49'),
    'pale': ramp('2e2220 5e4a42 8a7062 b09482 cfb5a0 e9d5bf e9d5bf'),
    'green': ramp('101a12 223826 35563a 4b7650 68966a 8db888 8db888'),
}
NAIL = ramp('14100f 1c1716 332a27 4a3d37 80695c a99a80 a99a80')
PLAIN = {
    'iron': ramp('101114 24262c 383c45 525763 737a87 a2a9b4 a2a9b4'),
    'horn': ramp('1c1a15 3f382a 655a41 8d805b b5a87c ddd0a4 ddd0a4'),
    'claw': ramp('1c1a15 655a41 8d805b b5a87c ddd0a4 f2e9c6 f2e9c6'),
    'wood': ramp('1c100a 3a2313 58361c 784d26 9a6a35 bd8b4b bd8b4b'),
    'red_cloth': ramp('21090c 4a1015 721a1f 992729 bd3b34 d95a45 d95a45'),
    'blue_cloth': ramp('08131a 102a39 19435a 25607a 388097 58a4ae 58a4ae'),
    'white_cloth': ramp('26262c 5a5a64 86868c aeada8 cfccc0 ebe8dc ebe8dc'),
    'black_cloth': ramp('0b0b0e 15161b 202229 2c2f38 3c404b 535866 535866'),
    'gold_cloth': ramp('241803 4c3307 76520b a17412 c9981f e8bd3c e8bd3c'),
    'ridge': ramp('101c33 1f3f70 2f5f9e 4a86c2 6fb0da 9fd6ea 9fd6ea'),
}
EYE_COLOURS = {'amber': ((128, 72, 26), (214, 140, 40)), 'brown': ((46, 28, 20), (110, 66, 36)), 'pale': ((90, 98, 96), (190, 204, 196)),
               'green': ((48, 70, 30), (132, 170, 60))}
# surfaces that take a material, and what they are when left alone
SLOTS = ('coat', 'mane', 'skin', 'nails', 'eyes', 'growth', 'horns', 'cloth', 'trim', 'wood', 'flame', 'gi', 'belt', 'glove', 'cuff', 'guru')
DEFAULTS = {'growth': 'stone_slab', 'trim': 'gold', 'flame': 'living_flame', 'guru': 'jade'}
NATURAL_MATERIALS = ('gold', 'silver', 'bronze', 'jade', 'ruby', 'sapphire', 'amethyst', 'royal_sapphire', 'stone_slab', 'pure_ice')
OWNER_SLOT = {'fur': 'coat', 'mane': 'mane', 'face': 'skin', 'skin': 'skin', 'ridge': 'skin', 'stripe': 'skin', 'iron': 'iron', 'hollow': 'skin', 'nail': 'nails',
              'claw': 'nails', 'growth': 'growth', 'horn': 'horns', 'cloth': 'cloth', 'trim': 'trim', 'gi': 'gi', 'belt': 'belt', 'glove': 'glove', 'cuff': 'cuff', 'guru': 'guru',
              'wood': 'wood', 'flame': 'flame'}
for _n in range(4):
    OWNER_SLOT[f'finger{_n}'] = 'skin'


def universal():
    return sorted(set(M.INDEXED) - set(M.PLAIN) - set(M.NC.NAMES) |
                  {k for k in M.ALIAS if k != 'natural' and not k.endswith(('_gallery', '_study'))})


def spec(**kw):
    """A full layer selection; anything not named takes the layer's first choice."""
    s = {k: v[0] for k, v in LAYERS.items()}
    s.update(coat='umber', skin='slate', mane='coat', cloth='red_cloth', gi='white_cloth', glove='red_cloth', materials={})
    for k, v in kw.items():
        assert k in s, k
        if k in LAYERS:
            assert v in LAYERS[k], (k, v)
        s[k] = v
    assert s['coat'] in COATS and s['skin'] in SKINS and s['mane'] in (*COATS, 'coat'), s
    for k, v in s['materials'].items():
        assert k in SLOTS and (v in universal() or v in PLAIN), (k, v)
    return s


def roll(rng, supernatural=False):
    """A random ape. A natural roll uses only real-animal parts and natural colours."""
    pick = lambda seq: seq[int(rng.integers(len(seq)))]
    kw = dict(coat=pick(['umber', 'black', 'russet', 'grey', 'golden', 'white']), skin=pick(['slate', 'black', 'tan', 'pink', 'blue', 'red', 'pale']))
    rare = {'hair': .6, 'beard': .2, 'moustache': .15, 'brows': .15, 'tail': .3, 'headwear': .25, 'neck': .25, 'waist': .15,
            'outfit': .3, 'gloves': .15, 'horns': .45, 'aura': .3, 'growth': .2, 'arm_count': .15, 'saddle': .2}
    for layer, choices in LAYERS.items():
        if layer == 'stance':
            continue
        odd = SUPERNATURAL.get(layer, set())
        natural = [c for c in choices if c not in odd]
        kw[layer] = pick(natural) if rng.random() < rare.get(layer, 1.0) else natural[0]
        if supernatural and odd and rng.random() < rare.get(layer, .4):
            kw[layer] = pick(sorted(odd))
    kw['gi'] = pick(['white_cloth', 'red_cloth', 'blue_cloth', 'black_cloth', 'gold_cloth'])
    kw['cloth'] = pick(['red_cloth', 'blue_cloth', 'gold_cloth'])
    kw['glove'] = pick(['red_cloth', 'blue_cloth'])
    if supernatural:
        everything = universal()
        kw['materials'] = {'coat': pick(everything)}
        if rng.random() < .5:
            kw['materials']['skin'] = pick(everything)
    return spec(**kw)


def shared(name, c, mask, tt, local, normal):
    """Colours for the masked pixels from the shared material library's own shader."""
    if name == 'ruby':
        return RUBY.PALETTE[RUBY.tone_slots(local[mask], None, tt[mask])]
    if name in M.INDEXED:
        slot = M.slots(name, tt[mask] + 1, local[mask], 'body', tuple(np.nonzero(mask)[::-1]))
        col = M.RAMPS[name][np.minimum(slot, 7)].copy()
        for k, v in M.HOT.get(name, {}).items():
            col[slot == k] = v
        return col
    # gallery hides shade surface samples themselves; hand them one sample per pixel
    q = local[mask]
    edge, cell = G.vor(q, 5.7)
    edge2, cell2 = G.vor(q + 13, 3.5)
    n = normal[mask]
    buf = dict(li=c['light'][mask], q=q, n=n, nc=n, hp=q, edge=edge, cell=cell, edge2=edge2, cell2=cell2,
               grain=G.hash3(np.floor(q * 1.7)), th=np.arctan2(q[:, 0], q[:, 1]), along=q[:, 2])
    return G.shade(buf, M.ALIAS.get(name, name))[0]


def render(s=None, facing='battle'):
    s = s or spec()
    model = build(s)
    if 'coat' in s['materials'] and s['materials']['coat'] not in PLAIN:                                   # a gem or metal ape is carved: shallower fur
        for p, own in zip(model['prims'], model['owner']):
            if own == 'fur':
                p['pamp'] *= .35
    c = engine.capture(model['prims'], FACINGS[facing], SIZE, PIVOT, SCALE)
    cov = c['cov']
    names = np.array(model['owner'] + [''])
    pid = np.clip(c['pid'], -1, len(names) - 1)
    own = np.where(cov, names[pid], '')
    grp = c['grp']
    fur = (own == 'fur') | (own == 'mane')

    soft = flatten(c['light'], grp * 8 + fur, cov)
    light = np.where(fur, .72 * c['light'] + .28 * soft, soft)
    light = (light - .5) * np.where(fur, 1.55, 1.3) + np.where(fur, .47, .49) - .18 * c['ao']
    tt = np.clip(np.where(own == 'hollow', 1, tones(light)), 1, 5)

    # where one part passes in front of another, the farther pixel steps down two tones
    depth = np.where(cov, c['depth'], 1e9)
    near_edge = np.zeros(cov.shape, bool)
    for dy, dx in ((0, 1), (0, -1), (1, 0), (-1, 0)):
        g, d = np.roll(grp, (dy, dx), (0, 1)), np.roll(depth, (dy, dx), (0, 1))
        near_edge |= cov & (d < depth - .8) & (g != grp) & (grp != EYES) & (g != EYES)
    tt[near_edge] = np.maximum(tt[near_edge] - 2, 1)
    digit = np.zeros(cov.shape, int)                     # a shadow line between fingers and toes
    for n in range(4):
        digit[own == f'finger{n}'] = n + 1
    for dy, dx in ((0, 1), (1, 0)):
        other = np.roll(digit, (dy, dx), (0, 1))
        tt[cov & (digit > 0) & (other > 0) & (digit != other)] = 1

    # the gi's open collar shows the chest beneath; its lapels and hems are a darker band
    lapel = np.zeros(cov.shape, bool)
    wear = own == 'gi'
    if wear.any():
        cam = c['cam']
        ys, xs = np.mgrid[0:SIZE[1], 0:SIZE[0]]
        hp = (((xs + .5 - cam.pivot[0]) / SCALE)[..., None] * cam.right + ((cam.pivot[1] - ys - .5) / SCALE)[..., None] * cam.up
              + (np.where(cov, c['depth'], 0) - 400.0)[..., None] * cam.fwd)
        cx, cy, cz = model['stance']['chest']
        half = (hp[..., 1] - (cy - 13)) * .46
        front = wear & (grp == 30) & (hp[..., 2] > cz + 4) & (hp[..., 1] < cy + 24)
        opening = front & (np.abs(hp[..., 0]) < half)
        lapel = front & ~opening & (np.abs(hp[..., 0]) < half + 3.2) & (half > -1.5)
        own = np.where(opening, 'skin', own)

    ink = c['border'] | (c['crease'] & (grp != EYES))
    local, normal = c['loc'], c['normal']
    rgb = np.zeros((*cov.shape, 3), np.uint8)

    def put(mask, colours_ramp):
        rgb[mask] = colours_ramp[tt[mask]]
        rgb[mask & ink] = colours_ramp[0]

    q = local / model['head_scale']
    x, y, z = q[..., 0], q[..., 1], q[..., 2]
    saddle_at = model['stance']['pelvis']
    saddle = np.zeros(cov.shape, bool)
    if s['saddle'] == 'silverback':
        cam = c['cam']
        ys, xs = np.mgrid[0:SIZE[1], 0:SIZE[0]]
        hp = (((xs + .5 - cam.pivot[0]) / SCALE)[..., None] * cam.right + ((cam.pivot[1] - ys - .5) / SCALE)[..., None] * cam.up
              + (np.where(cov, c['depth'], 0) - 400.0)[..., None] * cam.fwd)
        ragged = 2.5 * np.sin(hp[..., 0] * .9) + 2.0 * np.sin(hp[..., 1] * .7)
        saddle = cov & (own == 'fur') & (grp == 0) & (hp[..., 2] + ragged < saddle_at[2] + 13) & (hp[..., 1] + ragged > saddle_at[1] - 2)

    painted = np.zeros(cov.shape, bool)
    for slot in SLOTS:
        if slot == 'eyes':
            continue
        keys = [k for k, v in OWNER_SLOT.items() if v == slot]
        mask = cov & np.isin(own, keys)
        if not mask.any():
            continue
        painted |= mask
        name = s['materials'].get(slot)
        if slot == 'mane' and name is None:
            name = s['materials'].get('coat')
        name = name or DEFAULTS.get(slot)
        if slot in ('gi', 'glove') and name is None:
            put(mask, PLAIN[s[slot]])
            if slot == 'gi':
                rgb[mask & lapel & ~ink] = PLAIN[s[slot]][np.clip(tt[mask & lapel & ~ink] - 2, 1, 5)]
        elif name in PLAIN:
            put(mask, PLAIN[name])
        elif name:
            rgb[mask] = shared(name, c, mask, tt, local, normal)
            edge = RUBY.PALETTE[0] if name == 'ruby' else M.RAMPS[name][1] if name in M.INDEXED else G.P[M.ALIAS.get(name, name)][1]
            rgb[mask & ink] = edge
        elif slot in ('coat', 'mane'):
            put(mask, COATS[s['mane'] if slot == 'mane' and s['mane'] != 'coat' else s['coat']])
            put(mask & saddle, SILVER_SADDLE)
        elif slot == 'skin':
            put(mask & (own != 'ridge') & (own != 'stripe'), SKINS[s['skin']])
            put(mask & (own == 'stripe'), PLAIN['red_cloth'])
            put(mask & (own == 'ridge'), PLAIN['ridge'])
        elif slot == 'nails':
            put(mask & (own == 'nail'), NAIL)
            put(mask & (own == 'claw'), PLAIN['claw'])
        elif slot == 'horns':
            put(mask, PLAIN['horn'])
        elif slot == 'belt':
            put(mask, PLAIN['black_cloth'])
        elif slot == 'cuff':
            put(mask, PLAIN['white_cloth'])
        elif slot == 'cloth':
            put(mask, PLAIN[s['cloth']])
        else:
            put(mask, PLAIN['wood'])

    # ---- features painted in head-local coordinates, so they turn with the head
    face = cov & (grp == FACE)
    ax = np.abs(x)
    skin_edge = rgb[face & ink][0] if (face & ink).any() else SKINS[s['skin']][0]
    from .anatomy import HEADS, muzzle_long, muzzle_short, muzzle_snub, muzzle_proboscis
    parts = HEADS[s['head']]
    muzzle = next((n for f, n in ((muzzle_long, 'long'), (muzzle_short, 'short'), (muzzle_snub, 'snub'), (muzzle_proboscis, 'proboscis')) if f in parts), 'broad')
    reach = {'long': 4.6, 'short': -2.2, 'snub': -1.0}.get(muzzle, 0.0)
    mouth_y = -8.7 - .028 * ax ** 2 - .5 * np.maximum(0, 1 - ax / 2.5)
    rgb[face & (z > 8.5 + reach * .5) & (ax < 6.8) & (np.abs(y - mouth_y) < .52)] = skin_edge
    if muzzle != 'proboscis':
        ny = -3.0 if muzzle == 'snub' else -3.9
        nz = {'long': 18.0, 'short': 12.0, 'snub': 14.0}.get(muzzle, 14.0)
        rgb[face & (z > nz) & (((ax - 2.3) / 1.15) ** 2 + ((y - ny) / .8) ** 2 < 1)] = skin_edge

    # ---- eyes
    gem = s['materials'].get('eyes') or (s['eyes'] if s['eyes'] in ('sapphire', 'ruby') else None)
    if gem:
        cut = RUBY.PALETTE if gem == 'ruby' else M.RAMPS[gem][1:]
        deep, iris, pupil = (tuple(int(v) for v in cut[i]) for i in (3, 5, 1))
    else:
        (deep, iris), pupil = EYE_COLOURS[s['eyes']], (24, 18, 16)
    e = cov & (own == 'eye')
    if e.any():
        sg = np.sign(x)
        u = np.stack([sg * (x - sg * EYE_AT[0]) / EYE_R[0], (y - EYE_AT[1]) / EYE_R[1], (z - EYE_AT[2]) / EYE_R[2]], -1)
        u /= np.maximum(np.linalg.norm(u, axis=-1, keepdims=True), 1e-6)
        gaze = np.array([.10, -.02, 1.])
        f = u @ (gaze / np.linalg.norm(gaze))
        lid = .50 + .28 * u[..., 0]
        open_ = e & (u[..., 1] < lid)
        rgb[e] = SKINS[s['skin']][1]
        rgb[open_] = deep
        rgb[open_ & (f > .52)] = iris
        rgb[open_ & (f > .90)] = pupil
        rgb[e & (u[..., 1] >= lid) & (u[..., 1] < lid + .3)] = (30, 24, 22)
        for half in (e & (x < 0), e & (x > 0)):
            ys, xs = np.nonzero(half & open_ & (f > .90))
            if len(ys):
                k = np.lexsort((xs, ys))[0]
                rgb[ys[k], xs[k]] = (255, 244, 214)
    return np.dstack([rgb, np.where(cov, 255, 0)]).astype(np.uint8)
