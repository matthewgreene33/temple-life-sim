"""Spec -> sprite. Each layer is captured by the Mantis engine, painted, then merged by depth."""
from dataclasses import dataclass, field

import numpy as np
from mantis import engine as N, materials as M

from . import parts as P
from .skeleton import BODIES, POSES, joints

W, H, PIVOT = 240, 224, (120, 176)
FACINGS = {'down': 0, 'left': -90, 'right': 90, 'up': 180, 'battle': -25}


def ramp(s):
    return np.array([(0, 0, 0)] + [tuple(bytes.fromhex(c)) for c in s.split()], np.uint8)  # -, ink, five tones


# The ape's own natural pigments. Everything else comes from the universal library.
COATS = {
    'white': ramp('2a2c38 6d7286 9499ab bcc0ca dcdde0 f4f1ea'),
    'gold': ramp('2a1608 6b3a10 955514 bd751c da9a2e eec25a'),
    'grey': ramp('101116 24262f 363946 4b4f5e 646979 838896'),
    'black': ramp('08080b 14151b 1f202a 2c2e3b 3d404f 585c6e'),
    'russet': ramp('1d0c0a 45190f 682716 8d3a1d ae5427 cd7a3e'),
    'moss': ramp('171a12 2c3520 414d2a 5a6835 768443 9aa45c'),
}
SKINS = {
    'pink': ramp('2a1a1c 6e3f41 96595a b97873 d29a8c e6bca6'),
    'tan': ramp('17100f 3a2a28 54403b 6e574e 8a7265 a89080'),
    'slate': ramp('15100f 2e2421 433632 5a4a43 74625a 918076'),
    'red': ramp('230a0a 561513 7c201a a53024 c94a32 e4734a'),
    'blue': ramp('0d1826 274a68 366385 4d81a3 6ea3c0 9cc8da'),
}
FIXED = {'eye': ramp('1a1004 8a5a08 c98a10 eaac1c ffc936 ffe27a'), 'ink': ramp('120c0c 120c0c 120c0c 1c1414 1c1414 1c1414'),
         'tooth': ramp('2a2420 8c7f70 ada08e c9bda9 e0d6c2 f4ecda')}
PLAIN = {'red_cloth': ramp('2a0d10 5c161c 86212a ad2f33 cc4a41 e2705a'), 'blue_cloth': ramp('08161c 123241 1c5266 2a7486 43999f 6fc0bd'),
         'wood': ramp('1c100a 3f2614 5c3a1e 7a522a 98703c b89256'),
         'horn': ramp('1c1b18 4a4438 6e654f 968a6a bdb08a e0d6b0')}
SLOT_DEFAULT = {'coat': 'natural', 'mane': 'coat', 'skin': 'natural', 'eye': 'natural', 'claw': 'natural', 'growth': 'stone_slab', 'cloth': 'red_cloth',
                'trim': 'gold', 'blade': 'steel', 'saddle': 'silver_hair', 'horn': 'horn', 'flame': 'living_flame'}
PLAIN['silver_hair'] = ramp('2a2c38 5d6274 7d8294 a0a5b4 c2c5ce e4e3e2')
# Materials that exist in the real world; the rest of the shared library is supernatural.
NATURAL_MATERIALS = ('gold', 'silver', 'bronze', 'jade', 'ruby', 'sapphire', 'amethyst', 'royal_sapphire', 'stone_slab', 'pure_ice')


def universal():
    """Every material in the shared library, usable on any slot."""
    return sorted(set(M.INDEXED) | (set(M.ALIAS) - {'natural'} - {k for k in M.ALIAS if k.endswith('_gallery') or k.endswith('_study')}))


@dataclass
class Spec:
    body: str = 'lean'
    pose: str = 'guard'
    coat_colour: str = 'white'
    skin_colour: str = 'pink'
    cheeks: str = 'none'
    nose: str = 'flat'
    saddle: str = 'none'
    horns: str = 'none'
    extra_eye: str = 'none'
    aura: str = 'none'
    limbs: str = 'two_arms'
    plate: str = 'none'
    crest: str = 'none'
    face_hair: str = 'none'
    mouth: str = 'closed'
    tail: str = 'none'
    growth: str = 'none'
    head: str = 'none'
    neck: str = 'none'
    waist: str = 'none'
    wrists: str = 'none'
    back: str = 'none'
    weapon: str = 'none'
    materials: dict = field(default_factory=dict)      # slot -> universal or plain material
    overlay: str = ''                                  # frost, fire, thunder... on the coat

    def validate(self):
        assert self.body in BODIES and self.pose in POSES, (self.body, self.pose)
        for k, v in P.SLOTS.items():
            assert getattr(self, k) in v, (k, getattr(self, k))
        for k, v in self.materials.items():
            assert k in SLOT_DEFAULT and (v == 'natural' or v in PLAIN or v in universal()), (k, v)


def build(spec, pose=None, breath=0.0):
    j = joints(spec.body, pose or spec.pose, breath)
    L = P.Layers()
    for f in P.BASE:
        f(L, j)
    for slot, choices in P.SLOTS.items():
        f = choices[getattr(spec, slot)]
        if f:
            f(L, j)
    return L.items()


def paint(c, spec, slot):
    """RGB tile for one captured layer."""
    gem = spec.materials.get(slot)
    if slot == 'eye' and gem in M.RAMPS:                    # eyes are tiny: bright tones only, no ink
        yy, xx = c['px']
        rgb = np.zeros((*c['cov'].shape, 3), np.uint8)
        rgb[yy, xx] = M.RAMPS[gem][np.clip(c['idx'][yy, xx] + 1, 4, 6)]
        return rgb
    name = None
    mat = FIXED.get(slot) if spec.materials.get(slot, 'natural') == 'natural' else None
    if mat is None:
        name = spec.materials.get(slot, SLOT_DEFAULT[slot])
        if name == 'coat':                                # mane follows the coat unless set
            slot, name = 'coat', spec.materials.get('coat', 'natural')
    if name is not None and name != 'natural' and name not in PLAIN:
        return M.surface(c, name, spec.overlay if slot in ('coat', 'mane') else '', '', 'body')[0]
    yy, xx = c['px']
    tone = c['idx'][yy, xx].copy()
    if mat is None:
        if name in PLAIN:
            mat = PLAIN[name]
        elif slot == 'skin':
            mat = SKINS[spec.skin_colour]
        else:
            mat = COATS[spec.coat_colour]
            # fur: short vertical locks, one tone up or down, pinned to the rest-pose surface
            q = c['R']
            col = np.floor(q[:, 0] / 2.2) * 12.9898 + np.floor(q[:, 2] / 2.2) * 78.233
            lock = np.floor(q[:, 1] / 5.0 + np.mod(np.sin(col) * 43758.5453, 1.0))
            grain = np.mod(np.sin(col + lock * 37.719) * 24634.6345, 1.0)
            tone = np.where(tone > 1, np.clip(tone + (grain > .86) - (grain < .2), 2, 6), tone)
    rgb = np.zeros((*c['cov'].shape, 3), np.uint8)
    rgb[yy, xx] = mat[tone]
    return rgb


def render(spec, facing='battle', breath=0.0, only=None):
    """RGBA uint8 H x W. `only` = layer names to keep (for layer sheets)."""
    spec.validate()
    yaw = FACINGS[facing]
    posed, rest = build(spec, breath=breath), build(spec, pose='stand')
    out = np.zeros((H, W, 4), np.uint8)
    depth = np.full((H, W), np.inf)
    for (name, slot, prims), (_, _, still) in zip(posed, rest):
        if only and name not in only:
            continue
        c = N.capture(prims, yaw, still, PIVOT)
        tile = paint(c, spec, slot)
        yy, xx = np.nonzero(c['cov'])
        y, x = yy + c['y'], xx + c['x']
        ok = (y >= 0) & (y < H) & (x >= 0) & (x < W)
        yy, xx, y, x = yy[ok], xx[ok], y[ok], x[ok]
        near = c['dp'][yy, xx] < depth[y, x]
        yy, xx, y, x = yy[near], xx[near], y[near], x[near]
        out[y, x, :3] = tile[yy, xx]
        out[y, x, 3] = 255
        depth[y, x] = c['dp'][yy, xx]
    return out


def roll(rng, supernatural=False):
    """A random ape. Natural rolls use only real-world parts and pigments."""
    def pick(seq):
        return seq[int(rng.integers(len(seq)))]
    s = Spec(body=pick(list(BODIES)), pose=pick([p for p in POSES if p != 'stand']), coat_colour=pick(list(COATS)),
             skin_colour=pick(list(SKINS)))
    for slot, choices in P.SLOTS.items():
        odd = P.SUPERNATURAL.get(slot, set())
        natural = [c for c in choices if c not in odd]
        if supernatural and odd and rng.random() < .45:
            setattr(s, slot, pick(sorted(odd)))
        elif rng.random() < .4:
            setattr(s, slot, pick(natural))
    if supernatural:
        s.materials['coat'] = pick([m for m in universal() if m not in NATURAL_MATERIALS])
        if rng.random() < .6:
            s.materials['eye'] = pick(['ruby', 'sapphire', 'amethyst', 'gold', 'jade'])
    return s


# The three first body tests, now just presets of the same base.
PRESETS = {
    'old_master': Spec(body='lean', pose='crane', coat_colour='white', skin_colour='pink', face_hair='elder_beard',
                       tail='long', waist='sash'),
    'mountain_brute': Spec(body='brute', pose='knuckle', coat_colour='grey', skin_colour='tan', plate='breastbone',
                           crest='ridge', growth='stone'),
    'sword_thief': Spec(body='gibbon', pose='crouch', coat_colour='gold', skin_colour='slate', face_hair='ring',
                        crest='tuft', weapon='jian', materials={'cloth': 'blue_cloth'}),
}
