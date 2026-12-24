"""Spec -> sprite. Light is smoothed within each part and cut into five tones the Tortoise way, then
each surface takes a natural pigment or any material from the shared (Mantis) library."""
import os, sys

import numpy as np
from tortoise.paint import ramp, tones, flatten

from . import engine
from .anatomy import EYE_AT, EYE_R, FACE, EYES, LAYERS, SUPERNATURAL, build, phase_of

MANTIS = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'mantis', 'restored'))
if MANTIS not in sys.path:
    sys.path.insert(0, MANTIS)
from mantis import materials as M  # noqa: E402
_TOOLS = os.path.normpath(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', '..', '..', 'tools', 'monster_builder'))
sys.path.append(_TOOLS)
from shared_materials import ruby as RUBY  # noqa: E402  (the approved, universal Ruby)
import mantis_material_gallery as G  # noqa: E402
from tortoise.materials import GEMS as _TORTOISE_GEMS  # noqa: E402
from experiments import living_magma as MAGMA  # noqa: E402  (the preserved Living Magma colour field)

# Every gemstone is lit by the approved Ruby's optics; only its seven colours change.
_hex = lambda v: np.array([list(bytes.fromhex(h)) for h in v.split()], np.uint8)
GEMS = {name: _hex(v) for name, v in _TORTOISE_GEMS.items()}
GEMS['ruby'] = RUBY.PALETTE
GEMS['royal_sapphire'] = M.RAMPS['royal_sapphire'][1:8]
GEMS['emerald'] = _hex('08221a 0c4a35 0f7a52 18a86c 45d292 98f2c2 e4fff2')
GEMS['diamond'] = _hex('2b3550 56688c 8598bc b4c8e2 d6e8f6 f0faff ffffff')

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
    'cream': ramp('2a1f18 5a4636 8a7154 b89c76 dcc49a f4e6c4 f4e6c4'),
    'rose': ramp('26101a 501f34 7e3450 ab4e6c d2728a ee9fae ee9fae'),
    'teal': ramp('081a1c 10383a 1a5a58 267e76 3ca496 68c8b4 68c8b4'),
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
    'straw': ramp('241a0a 4d3a16 7a5f26 a5873a cbae55 e8d080 e8d080'),
    'green_cloth': ramp('0b1a10 17351f 235232 327046 469060 66b07c 66b07c'),
    'saffron': ramp('2a1002 562406 843c0a b35a0e d97c18 f2a436 f2a436'),
    'tiger': ramp('261405 56300a 8a5210 b97518 e09c28 f7c248 f7c248'),
    'cloud': ramp('5a6478 8c9ab2 b4c2d6 d4e0ee ecf4fa ffffff ffffff'),
    'spirit': ramp('0e3a44 1f7a86 38b4bc 6ce0da aaf6ea e4fffa e4fffa'),
    'cap': ramp('22080c 521216 861e1c b8322a dc563c f08462 f08462'),
    'flame_red': ramp('3a0804 6e1206 a8200a d23a0e ea5a14 f57e22 f57e22'),
    'turtle': ramp('141a10 26301c 3c4a2a 586a39 7b8c4c a3b066 a3b066'),
    'ridge': ramp('101c33 1f3f70 2f5f9e 4a86c2 6fb0da 9fd6ea 9fd6ea'),
}
EYE_COLOURS = {'amber': ((128, 72, 26), (214, 140, 40)), 'brown': ((46, 28, 20), (110, 66, 36)), 'pale': ((90, 98, 96), (190, 204, 196)),
               'green': ((48, 70, 30), (132, 170, 60)), 'blind': ((150, 156, 164), (214, 220, 224)), 'blood': ((96, 8, 8), (222, 36, 24))}
# surfaces that take a material, and what they are when left alone
SLOTS = ('coat', 'mane', 'skin', 'nails', 'eyes', 'growth', 'horns', 'cloth', 'trim', 'wood', 'flame', 'gi', 'belt', 'glove', 'cuff', 'guru', 'wrap', 'straw', 'banner', 'feather', 'petal', 'quill', 'crystal', 'stem', 'cap', 'cloud', 'orb',
         'tiger', 'robe', 'vest', 'drip', 'drip_skin', 'moss', 'crust', 'gills', 'ivory', 'stalk', 'seed', 'ember', 'smoke', 'tongue', 'leather', 'jewel', 'shades')
DEFAULTS = {'growth': 'stone_slab', 'trim': 'gold', 'guru': 'jade', 'jewel': 'ruby', 'crystal': 'diamond'}
NATURAL_MATERIALS = ('gold', 'silver', 'bronze', 'jade', 'ruby', 'sapphire', 'amethyst', 'royal_sapphire', 'stone_slab', 'pure_ice')
OWNER_SLOT = {'fur': 'coat', 'mane': 'mane', 'face': 'skin', 'skin': 'skin', 'ridge': 'skin', 'stripe': 'skin', 'iron': 'iron', 'hollow': 'skin', 'nail': 'nails',
              'claw': 'nails', 'growth': 'growth', 'horn': 'horns', 'cloth': 'cloth', 'trim': 'trim', 'gi': 'gi', 'belt': 'belt', 'wrap': 'wrap', 'straw': 'straw', 'banner': 'banner', 'feather': 'feather', 'petal': 'petal', 'quill': 'quill', 'crystal': 'crystal', 'stem': 'stem', 'cap': 'cap', 'cloud': 'cloud', 'orb': 'orb', 'tiger': 'tiger', 'robe': 'robe', 'vest': 'vest', 'drip': 'drip', 'drip_skin': 'drip_skin', 'moss': 'moss', 'crust': 'crust', 'gills': 'gills', 'ivory': 'ivory', 'stalk': 'stalk', 'seed': 'seed', 'ember': 'ember', 'smoke': 'smoke', 'tongue': 'tongue', 'leather': 'leather', 'jewel': 'jewel', 'shades': 'shades', 'glove': 'glove', 'cuff': 'cuff', 'guru': 'guru',
              'wood': 'wood', 'flame': 'flame'}
for _n in range(4):
    OWNER_SLOT[f'finger{_n}'] = 'skin'


PIGMENTS = ('grass_green', 'olive', 'dry_grass', 'woodland', 'dead_leaf', 'bark', 'lichen', 'orchid', 'chitin')


FX = {
    'fx_flame': ramp('a62f1c a42c19 de411d ff6924 ffae36 ffe35a fff7b5'),
    'fx_hot': ramp('de411d ff6924 ffae36 ffe35a fff7b5 fff7b5 fff7b5'),
    'fx_ice': ramp('2f5266 5a8ea6 86bcd0 ace0ea d2f4f6 f4ffff ffffff'),
    'fx_arc': ramp('4a5cf0 6e8cff 96dcff c8f0ff f5ffff ffffff ffffff'),
    'fx_boil': ramp('3a1a14 6e2c20 a0522e c8862e e4c040 f8e878 fffbc0'),
    'fx_rock': ramp('121114 232226 36343a 4a484e 63606a 807c86 807c86'),
    'fx_stem': ramp('30231b 493324 6b4a30 8f6540 ab8457 c8a473 f0d9a6'),
    'fx_leaf': ramp('1c3520 294b24 3c672e 57873a 80aa45 b2ce65 e1eaa0'),
    'fx_petal': ramp('66404b 9a5266 b86d81 d88d9b eab5b4 f3d6c5 fff0d1'),
    'fx_pollen': ramp('7a5512 a87a1c d8a828 f4cc44 fce47a fff6b8 fff6b8'),
    'fx_gap': ramp('120d0c 1c1412 281c18 35251e 453028 55392e 55392e'),
    'fx_bone': ramp('3a3024 6e5e46 9a886a c4b290 e2d4b0 f6eed4 fffaea'),
    'fx_mist': ramp('8eacb2 a4bfc1 b9d0d0 d2e4e0 e8f5ef ffffff ffffff'),
    'fx_shadow': ramp('191225 241b39 33263f 4d365f 634b75 82698e b69fbd'),
}
GLOWING = ('fx_flame', 'fx_hot', 'fx_arc', 'fx_pollen')


def universal():
    """Every primary and study material in docs/art/UNIVERSAL_MATERIALS.md (natural is "no material"),
    plus the extra gemstones. Retired ones stay out."""
    library = set(M.INDEXED) - set(M.PLAIN) - set(M.NC.NAMES)
    library |= {k for k in M.ALIAS if k != 'natural' and not k.endswith(('_gallery', '_study'))}
    return sorted((library | set(GEMS) | set(PIGMENTS) | {'living_magma'}) - {'thousand_eyed', 'thicket'})


def spec(**kw):
    """A full layer selection; anything not named takes the layer's first choice."""
    s = {k: v[0] for k, v in LAYERS.items()}
    s.update(coat='umber', skin='slate', mane='coat', cloth='red_cloth', gi='white_cloth', glove='red_cloth', materials={}, frame=0, anim=None, graft_legs=None, graft_arms=None)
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
    kw = dict(coat=pick(['umber', 'black', 'russet', 'grey', 'golden', 'white', 'cream']), skin=pick(['slate', 'black', 'tan', 'pink', 'blue', 'red', 'pale']))
    rare = {'hair': .7, 'beard': .2, 'moustache': .15, 'brows': .45, 'tail': .4, 'tufts': .3, 'headwear': .35, 'back': .25, 'neck': .3,
            'waist': .25, 'outfit': .3, 'cheek_fur': .3, 'mouth': .25, 'eyewear': .18, 'jewellery': .18, 'marks': .22, 'gloves': .25, 'horns': .5, 'aura': .35, 'growth': .1, 'arm_count': .1, 'saddle': .2}
    for layer, choices in LAYERS.items():
        if layer == 'stance':
            continue
        odd = SUPERNATURAL.get(layer, set())
        natural = [c for c in choices if c not in odd]
        kw[layer] = pick(natural) if rng.random() < rare.get(layer, 1.0) else natural[0]
        if supernatural and odd and rng.random() < rare.get(layer, .5) * .8:
            kw[layer] = pick(sorted(odd))
    kw['mane'] = 'white' if rng.random() < .3 else 'black' if rng.random() < .15 else 'coat'
    kw['gi'] = pick(['white_cloth', 'red_cloth', 'blue_cloth', 'black_cloth', 'gold_cloth', 'green_cloth', 'saffron'])
    kw['cloth'] = pick(['red_cloth', 'blue_cloth', 'gold_cloth', 'green_cloth'])
    kw['glove'] = pick(['red_cloth', 'blue_cloth', 'black_cloth'])
    if supernatural:
        everything = universal()
        if rng.random() < .75:
            kw['materials'] = {'coat': pick(everything)}
            if rng.random() < .4:
                kw['materials']['skin'] = pick(everything)
    return spec(**kw)


STORM = ramp('0c0a1c 1a1636 28224e 393268 4d4686 6a64a8 8884c4')
BOLT_HALO, BOLT, BOLT_CORE = (96, 110, 255), (150, 220, 255), (245, 255, 255)


def thunderhide(mask, tt, local, frame):
    """Storm cloud skin with forked veins of lightning. Veins are cracks of a rest-space cell field, so they
    stay on the body; only some are lit in each frame, which makes the strikes jump about."""
    q = local[mask]
    warp = q + 2.2 * np.sin(q[:, [1, 2, 0]] * .55)              # jagged, not smooth
    edge, cell = G.vor(warp, 14.0)
    cloud = np.sin(q[:, 0] * .19 + 1.7 * np.sin(q[:, 1] * .14)) * np.sin(q[:, 2] * .17 + q[:, 1] * .11)
    col = STORM[np.clip(tt[mask] - 1 + (cloud > .3).astype(int), 1, 5)]
    lit = np.mod(cell * 7.0 + frame / 6.0, 1.0) < .17          # a few strikes at a time
    col[(edge < 1.1) & lit] = BOLT_HALO
    col[(edge < .55) & lit] = BOLT
    return col


def eye_ramp(name):
    """Seven colours, dark to light, for an eye cut from any universal material."""
    if name in GEMS:
        return GEMS[name]
    if name in M.INDEXED:
        return M.RAMPS[name][1:]
    full = MAGMA.PALETTE if name == 'living_magma' else STORM if name == 'thunder' else PLAIN[name] if name in PLAIN else G.P[M.ALIAS.get(name, name)]
    return [full[int(round(i))] for i in np.linspace(0, len(full) - 1, 7)]


def shared(name, c, mask, tt, local, normal):
    """Colours for the masked pixels from the shared material library's own shader."""
    if name == 'living_magma':
        return MAGMA.magma_rgb(local[mask], c['light'][mask])
    if name == 'thunder':
        return thunderhide(mask, tt, local, c['frame'])
    if name in GEMS:
        return GEMS[name][RUBY.tone_slots(local[mask], None, tt[mask])]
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


def render(s=None, facing='battle', pitch=None, with_depth=False):
    s = s or spec()
    model = build(s)
    if 'coat' in s['materials'] and s['materials']['coat'] not in PLAIN:                                   # a gem or metal ape is carved: shallower fur
        for p, own in zip(model['prims'], model['owner']):
            if own == 'fur':
                p['pamp'] *= .35
    c = engine.capture(model['prims'], FACINGS[facing], SIZE, PIVOT, SCALE, pitch)
    cov, cam = c['cov'], c['cam']       # cam: also for a body drawn without its clothes (render_injuries.py)
    c['frame'] = s['frame']
    names = np.array(model['owner'] + [''])
    pid = np.clip(c['pid'], -1, len(names) - 1)
    own = np.where(cov, names[pid], '')
    grp = c['grp']
    fur = (own == 'fur') | (own == 'mane')

    soft = flatten(c['light'], grp * 8 + fur, cov)
    light = np.where(fur, .72 * c['light'] + .28 * soft, soft)
    light = (light - .5) * np.where(fur, 1.55, 1.3) + np.where(fur, .47, .49) - .18 * c['ao']
    tt = np.clip(np.where(own == 'hollow', 1, tones(light)), 1, 5)

    if 'living_bone' in (s['materials'].get('coat'), s['materials'].get('skin')):
        hide = cov & np.isin(own, ('fur', 'skin'))
        tt[hide] = np.maximum(tt[hide] - 2, 1)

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
    hp = None
    wear = np.isin(own, ('gi', 'robe', 'vest'))
    if wear.any():
        cam = c['cam']
        ys, xs = np.mgrid[0:SIZE[1], 0:SIZE[0]]
        hp = (((xs + .5 - cam.pivot[0]) / SCALE)[..., None] * cam.right + ((cam.pivot[1] - ys - .5) / SCALE)[..., None] * cam.up
              + (np.where(cov, c['depth'], 0) - 400.0)[..., None] * cam.fwd)
        cx, cy, cz = model['stance']['chest']
        hx, hy, hz = hp[..., 0], hp[..., 1], hp[..., 2]
        # wrinkles: folds sag from the shoulders and bunch above the belt
        sag = np.sin(hy * .52 + .020 * hx ** 2 + 1.7 * np.sin(hx * .17 + hz * .13))
        pull = np.sin((np.abs(hx) * .50 - hy * .38) + 1.3 * np.sin(hz * .19))
        by = model['stance']['belly'][1]
        here = np.sin(hx * .21 + hy * .13 + 1.0) * np.sin(hy * .17 - hz * .23 + hx * .05) > .12      # short folds, not stripes
        fold = np.where(np.abs(hy - by) < 14, pull, sag)
        dark, light = wear & here & (fold > .72), wear & here & (fold < -.82)
        tt[dark] = np.maximum(tt[dark] - 1, 1)
        tt[light] = np.minimum(tt[light] + 1, 5)
        half = (hp[..., 1] - (cy - 13)) * .46
        front = wear & (own != 'robe') & (grp == 30) & (hp[..., 2] > cz + 4) & (hp[..., 1] < cy + 24)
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
        if slot == 'drip':
            name = s['materials'].get('coat')
        if slot == 'drip_skin':
            name = s['materials'].get('skin')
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
            where = local
            if name in ('living_flame', 'fire', 'living_magma'):
                beat = phase_of(s)
                where = local + np.array([0.0, 2.6 * np.cos(beat), 2.6 * np.sin(beat)])
            rgb[mask] = shared(name, c, mask, tt, where, normal)
            edge = MAGMA.PALETTE[0] if name == 'living_magma' else STORM[0] if name == 'thunder' else GEMS[name][0] if name in GEMS else M.RAMPS[name][1] if name in M.INDEXED else G.P[M.ALIAS.get(name, name)][1]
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
        elif slot in ('robe', 'vest'):
            put(mask, PLAIN[s['gi']])
            if slot == 'robe':                       # patchwork seams and a gold border
                seam = mask & ((np.abs(np.mod(hp[..., 0] + hp[..., 1] * .6, 15) - 7.5) > 6.7) | (np.abs(np.mod(hp[..., 1] - hp[..., 0] * .3, 17) - 8.5) > 7.7))
                rgb[seam & ~ink] = PLAIN['gold_cloth'][tt[seam & ~ink]]
        elif slot == 'moss':
            put(mask, PLAIN['green_cloth'])
            put(mask & (np.sin(local[..., 0] * 1.7) * np.sin(local[..., 2] * 1.9) > .45), PLAIN['straw'])
        elif slot == 'crust':
            put(mask, PLAIN['iron'])
        elif slot == 'flame':
            put(mask, PLAIN['flame_red'])
        elif slot in ('ivory', 'seed', 'stalk', 'ember', 'smoke', 'tongue', 'leather'):
            put(mask, PLAIN[{'ivory': 'white_cloth', 'seed': 'straw', 'stalk': 'green_cloth', 'ember': 'flame_red',
                             'smoke': 'cloud', 'tongue': 'cap', 'leather': 'black_cloth'}[slot]])
        elif slot == 'shades':                       # near-black glass with a slanted glint on each lens
            rgb[mask] = (18, 20, 30)
            rgb[mask & (y < .2)] = (34, 44, 70)
            slant = x + 1.1 * y - np.sign(x) * 4.9
            rgb[mask & (slant > -.2) & (slant < 1.5) & (y > -.6)] = (196, 224, 255)
            rgb[mask & (slant > 2.3) & (slant < 3.1) & (y > 0)] = (120, 160, 210)
            rgb[mask & ink] = (8, 8, 12)
        elif slot == 'gills':
            put(mask, PLAIN['horn'])
        elif slot == 'wrap':
            put(mask, PLAIN['white_cloth'])
        elif slot == 'straw':
            put(mask, PLAIN['straw'])
            put(mask & (np.mod(local[..., 0] * 1.0 + local[..., 2], 4.0) < 1.0), PLAIN['wood'])
        elif slot in ('banner', 'petal'):
            put(mask, PLAIN[s['cloth']])
        elif slot == 'feather':
            put(mask, PLAIN['red_cloth'])
            put(mask & (np.mod(c['loc'][..., 2], 7.0) < 2.4), PLAIN['gold_cloth'])
        elif slot == 'quill':
            put(mask, PLAIN['horn'])
            put(mask & (np.mod(c['loc'][..., 2], 14.0) < 3.5), PLAIN['black_cloth'])
        elif slot == 'stem':
            put(mask, PLAIN['horn'])
        elif slot == 'cap':
            put(mask, PLAIN['cap'])
            spots = mask & (np.sin(local[..., 0] * 1.1) * np.sin(local[..., 2] * 1.1) * np.sin(local[..., 1] * 1.3 + 1) > .28)
            put(spots, PLAIN['white_cloth'])
        elif slot == 'cloud':
            put(mask, PLAIN['cloud'])
        elif slot == 'orb':
            put(mask, PLAIN['spirit'])
        elif slot == 'tiger':
            put(mask, PLAIN['tiger'])
            put(mask & (np.sin(c['loc'][..., 0] * .9 + c['loc'][..., 2] * .5 + 2.2 * np.sin(c['loc'][..., 1] * .5)) > .55), PLAIN['black_cloth'])
        elif slot == 'belt':
            put(mask, PLAIN['black_cloth'])
        elif slot == 'cuff':
            put(mask, PLAIN['white_cloth'])
        elif slot == 'cloth':
            put(mask, PLAIN[s['cloth']])
        else:
            put(mask, PLAIN['wood'])

    fire = cov & (own == 'flame')
    if fire.any() and not s['materials'].get('flame'):
        cam = c['cam']                                 # height above the shoulders, with a ragged edge
        ys, xs = np.mgrid[0:SIZE[1], 0:SIZE[0]]
        at = (((xs + .5 - cam.pivot[0]) / SCALE)[..., None] * cam.right + ((cam.pivot[1] - ys - .5) / SCALE)[..., None] * cam.up
              + (np.where(cov, c['depth'], 0) - 400.0)[..., None] * cam.fwd)
        beat = phase_of(s)
        rise = at[..., 1] - model['stance']['hump'][1] + 4.5 * np.sin(at[..., 0] * .38 + at[..., 1] * .12 - beat) + 2.0 * np.sin(at[..., 0] * .9 + beat)
        rgb[fire] = PLAIN['flame_red'][np.clip(tt + 1, 1, 5)][fire]
        rgb[fire & (rise < 36)] = (232, 90, 20)
        rgb[fire & (rise < 24)] = (246, 140, 28)
        rgb[fire & (rise < 12)] = (255, 200, 56)
        rgb[fire & (rise < 1)] = (255, 236, 150)
        rgb[fire & ink] = (120, 26, 10)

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

    # ---- marks painted on the bare face
    mark = s['marks']
    if mark != 'none':
        bare = face & np.isin(own, ('face', 'ridge', 'stripe'))
        def daub(where, colour):
            rgb[bare & where & ~ink] = colour
        if mark == 'scar':                              # one clean slash from brow to cheek, through the eye
            slash = (face | (cov & (own == 'eye'))) & (np.abs(x - (5.0 + .26 * y)) < .65) & (y > -8) & (y < 9)
            rgb[slash] = (236, 176, 160)
        elif mark == 'war_paint':
            daub((ax > 2.6) & (ax < 11) & (np.abs(y + 2.6 + .25 * ax - 1.2) < .85), (196, 40, 30))
            daub((ax > 3.2) & (ax < 11) & (np.abs(y + 5.6 + .25 * ax - 1.2) < .75), (196, 40, 30))
            daub((ax < 1.1) & (y > -2) & (y < 9), (196, 40, 30))
        elif mark == 'opera_mask':                     # white round the eyes, red flare to the brow
            ring = ((ax - 5.0) / 4.6) ** 2 + ((y - 1.0) / 4.8) ** 2
            daub(ring < 1, (236, 232, 220))
            daub((ring >= 1) & (ring < 1.45), (30, 24, 28))
            daub((ax < 1.6 + np.maximum(0, y - 3) * .5) & (y > -3), (200, 34, 34))
            daub((ax > 2) & (np.abs(y - 4.4 - .5 * (ax - 2)) < 1.0) & (ax < 9), (200, 34, 34))
        else:
            dots = (np.sin(x * 2.3) * np.sin(y * 2.7 + z) > .55) & (y < -1) & (y > -8)
            daub(dots, SKINS[s['skin']][1])

    # ---- grafted Tortoise legs keep their own scaled hide
    m = cov & (own == 'turtle_leg')
    if m.any():
        edge, _ = G.vor(local[m], 4.6)
        put(m, PLAIN['turtle'])
        seam = m.copy()
        seam[m] = edge < .7
        rgb[seam & ~ink] = PLAIN['turtle'][np.clip(tt - 1, 1, 5)][seam & ~ink]
    put(cov & (own == 'turtle_claw'), PLAIN['claw'])
    put(cov & (own == 'scythe'), M.RAMPS['chitin'][1:8])           # the Mantis's own chitin colours
    put(cov & (own == 'scythe_spine'), PLAIN['claw'])

    # ---- material effects
    for name, colours in FX.items():
        m = cov & (own == name)
        if not m.any():
            continue
        if name in GLOWING:                                 # light of its own: no shadow side, no black outline
            lit = np.clip(tt + 1, 2, 5)
            rgb[m] = colours[lit[m]]
            rgb[m & ink] = colours[1]
        else:
            put(m, colours)

    # ---- eyes
    gem = s['materials'].get('eyes') or (s['eyes'] if s['eyes'] in SUPERNATURAL['eyes'] else None)
    if gem:
        cut = eye_ramp(gem)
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
    alpha = np.where(cov, 255, 0)
    for name in ('fx_mist', 'fx_shadow'):
        blobs = [v for v in model['veils'] if v[0] == name]
        if not blobs:
            continue
        cam = c['cam']
        ys, xs = np.mgrid[0:SIZE[1], 0:SIZE[0]] + .5
        thick = np.zeros(cov.shape)
        body = np.where(cov, c['depth'], 1e9)
        for n, (_, q, rx, ry) in enumerate(blobs):
            at = cam.to_cam(q)
            sx, sy = PIVOT[0] + at[0] * SCALE, PIVOT[1] - at[1] * SCALE
            dx, dy = (xs - sx) / (rx * SCALE), (ys - sy) / (ry * SCALE)
            dy = dy + .35 * np.sin(dx * 2.4 + n - phase_of(s))                  # a slow curl through each ribbon
            z = (q - 0) @ cam.fwd + 400.0                        # this ribbon's depth, to tuck it behind the body
            thick += np.where(body > z - 4, np.exp(-(dx * dx + dy * dy) * 1.4), 0)
        strength = .9 if name == 'fx_shadow' else .75
        a = np.round(np.minimum(1 - np.exp(-thick * 1.1), strength) * 6) / 6      # stepped, like the Mantis mist
        m = a > .1
        col = FX[name][np.clip(np.round(2 + a * 3).astype(int), 1, 5)]
        behind = m & cov
        rgb[behind] = (rgb[behind] * (1 - a[behind][:, None]) + col[behind] * a[behind][:, None]).astype(np.uint8)
        rgb[m & ~cov] = col[m & ~cov]
        alpha = np.where(m & ~cov, np.maximum(alpha, (a * 255).astype(int)), alpha)
    out = np.dstack([rgb, alpha]).astype(np.uint8)
    if with_depth:    # sprite pixels behind the pivot plane, for the battle view; infinite off the body
        return out, np.where(cov, (c['depth'] - 400.0) * cam.scale, np.inf)
    return out
