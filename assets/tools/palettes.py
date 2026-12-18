"""Palette ramps for the grey-index sprites.

A palette row has 16 slots (matching index_to_grey in sdf3d.py):
  0 transparent, 1 outline, 2..6 shade ramp (dark -> light), 7 sheen,
  8..15 per-family "fixed" slots (trim, eye white, lips, tie, pin...).
Ramps are hue-shifted the way pixel artists do it: shadows drift cool and
desaturate a touch, highlights drift warm.
"""
import colorsys
import numpy as np


def _hex(h):
    h = h.lstrip('#')
    return tuple(int(h[i:i + 2], 16) / 255 for i in (0, 2, 4))


def ramp(base, n=5, spread=0.62, hue_shift=0.035, sat_shift=0.10, outline_dark=0.32,
         warm=True):
    """Return [outline, s1..sn, sheen] as 0-255 tuples around `base`."""
    r, g, b = _hex(base) if isinstance(base, str) else base
    h, s, v = colorsys.rgb_to_hsv(r, g, b)
    out = []
    for i in range(n):
        t = (i - (n - 1) * 0.6) / (n - 1)          # mid tone sits slightly above centre
        vv = np.clip(v + t * spread * max(v, 0.4), 0.04, 1.0)
        # cool shadows (toward blue ~0.62), warm lights (toward orange ~0.1)
        target = 0.66 if t < 0 else 0.11
        dh = ((target - h + 0.5) % 1.0) - 0.5      # shortest way round the wheel
        hh = h + dh * min(1.0, abs(t) * hue_shift * 4) if warm else h
        ss = np.clip(s * (1 + (-t) * sat_shift) + (0.04 if t < 0 else -0.02) * abs(t), 0, 1)
        out.append(colorsys.hsv_to_rgb(hh % 1.0, ss, vv))
    oh, os_, ov = colorsys.rgb_to_hsv(*out[0])
    odh = ((0.75 - oh + 0.5) % 1.0) - 0.5
    outline = colorsys.hsv_to_rgb((oh + odh * 0.25) % 1, min(1, os_ * 1.1 + 0.08), ov * outline_dark / max(spread, .3) * 0.9)
    sh = colorsys.rgb_to_hsv(*out[-1])
    sheen = colorsys.hsv_to_rgb(sh[0], sh[1] * 0.55, min(1, sh[2] * 1.12 + 0.05))
    cols = [outline] + out + [sheen]
    return [tuple(int(round(c * 255)) for c in col) for col in cols]


def row(main, fixed=None):
    """16-slot RGBA row. main = ramp() list (7 entries), fixed = {slot: hex}."""
    r = [(0, 0, 0, 0)] * 16
    for i, c in enumerate(main):
        r[1 + i] = (*c, 255)
    for k, v in (fixed or {}).items():
        c = _hex(v)
        r[k] = (*[int(round(x * 255)) for x in c], 255)
    return r


# --------------------------------------------------------------- libraries

SKIN = {          # 8 ramps, pale to deep
    'porcelain': '#f3d6bd', 'ivory': '#ebc8a6', 'warm': '#e0b48c', 'honey': '#d4a072',
    'olive': '#c19068', 'tan': '#ad7a52', 'bronze': '#8f5f3e', 'umber': '#6e4630',
}
HAIR = {
    'black': '#2b2730', 'blue_black': '#232838', 'dark_brown': '#3d2a22', 'brown': '#5a3b29',
    'salt_pepper': '#6d6870', 'grey': '#9a979c', 'white': '#d9d6d2',
    # natural variety: warm browns, reds, rare blondes
    'chestnut': '#6e4429', 'auburn': '#7a3a24', 'ginger': '#a8522a', 'copper': '#b8683a',
    'dirty_blond': '#a08452', 'golden': '#c9a45a', 'ash_blond': '#b7ad92', 'silver': '#c4c7cf',
    # dyes and spirit-touched hair, for the odd and the gifted
    'indigo_dye': '#2c3f86', 'crimson_dye': '#9c2b36', 'jade_dye': '#2f8a6a', 'plum_dye': '#6a3a7a',
    'sky_dye': '#5a8fc4', 'rose_dye': '#c0647c',
}
HAIR_COMMON = ['black'] * 5 + ['blue_black'] * 2 + ['dark_brown'] * 2 + ['brown', 'chestnut']
HAIR_RARE = ['auburn', 'ginger', 'copper', 'dirty_blond', 'golden', 'ash_blond']
HAIR_DYED = ['indigo_dye', 'crimson_dye', 'jade_dye', 'plum_dye', 'sky_dye', 'rose_dye']
HAIR_OLD = ['grey', 'white', 'salt_pepper', 'silver']
CLOTH = {         # rank colours (Systems Map: final colours TBD) + hall sashes + lay dyes
    'outer_grey': '#8e8f8a', 'inner_ochre': '#b98a45', 'core_saffron': '#d98a2b',
    'elder_red': '#8e2f2a', 'abbot_gold': '#d4ad4a', 'novice_brown': '#7b5d45',
    'hall_indigo': '#3f4f86', 'hall_jade': '#3f8a6c', 'hall_crimson': '#b5373a',
    'hall_plum': '#6e3f78', 'hall_sky': '#5b8fbf', 'hall_umber': '#6a4b32',
    'lay_blue': '#56709a', 'lay_green': '#6f8a55', 'lay_rose': '#b7737a', 'undyed': '#cfc4ad',
    'dark_cloth': '#3a3a40',
}
SHOES = {'black_cloth': '#2f2d33', 'straw': '#c7a764', 'brown_leather': '#6b4a33', 'white_sock': '#ddd8cc'}
TIES = {'red': '#b53a33', 'white': '#e6e1d6', 'black': '#2a2a2e', 'blue': '#3f5f9a', 'jade': '#4f9a78'}
PINS = {'wood': '#8a5a34', 'jade': '#7cc4a0', 'silver': '#c9ccd4', 'gold': '#e0b84a'}
EYES = {'dark': '#231a1c', 'brown': '#4a2c20', 'amber': '#8a5a1e', 'grey': '#4a4f5a'}

MATERIALS = {'wood': '#8a5a34', 'bamboo': '#b9a35a', 'iron': '#6c7078', 'bronze': '#a8763a',
             'jade': '#69b08a', 'gold': '#e0b84a', 'paper': '#e8dfc8', 'stone': '#8d8a82'}


# -------------------------------------------------- weapons & accessories
BLADE_MATS = {'steel': '#aeb6c2', 'bright_steel': '#d4dae4', 'dark_iron': '#5d636e', 'bronze': '#b0803f',
              'jade_blade': '#7fc4a0', 'black_iron': '#34363e'}
HILT_METALS = {'brass': '#c49a3e', 'iron': '#6c7078', 'bronze': '#a8763a', 'silver': '#c9ccd4', 'jade': '#69b08a'}
WRAPS = {'red_cord': '#a8302c', 'black_cord': '#2f2d33', 'white_cord': '#d8d2c2', 'blue_cord': '#3f5f9a', 'leather': '#6b4a33'}
GEMS = {'ruby': '#c0283a', 'jade': '#4fbf8a', 'sapphire': '#3a62c4', 'amber': '#e0a030', 'pearl': '#f0ece0'}
SILKS = {'red': '#b53a33', 'white': '#e6e1d6', 'black': '#2a2a2e', 'blue': '#3f5f9a', 'jade': '#4f9a78',
         'gold': '#d4ad4a', 'purple': '#6e3f78'}
BEADS = {'sandalwood': '#8a5a34', 'rosewood': '#5a2a22', 'jade_beads': '#69b08a', 'bone': '#e0d8c0',
         'amber_beads': '#c8883a', 'black_wood': '#2a2226'}
CAPS = {'black_cap': '#2c2a30', 'indigo_cap': '#2c3f6a', 'straw_hat': '#cdb36a', 'white_cap': '#d8d4c8', 'brown_cap': '#6a4a33'}
LEATHERS = {'brown': '#7a5236', 'tan': '#b08a58', 'black': '#2f2d33', 'green_cloth': '#56703f', 'blue_cloth': '#4a6aa0'}
MARK_COLS = {'scar_pink': '#c98678', 'war_red': '#b5372f', 'ink_blue': '#3a4f8a', 'soot': '#3a3236', 'white_paint': '#e6e1d6'}


def _hexs(c):
    return '#%02x%02x%02x' % tuple(c[:3])


def blade_row(mat='steel'):
    """Blade steel. Slot 7 (sheen) is the bright edge line."""
    return row(ramp(BLADE_MATS[mat], spread=0.75, outline_dark=0.5, hue_shift=0.02))


def hilt_row(metal='brass', wrap='red_cord', gem='jade'):
    """main ramp = guard/pommel metal; 8,9,10 = grip wrap dark/mid/light; 11,12 = gem."""
    w = ramp(WRAPS[wrap], spread=0.6)
    g = ramp(GEMS[gem], spread=0.5)
    return row(ramp(HILT_METALS[metal], spread=0.7),
               {8: _hexs(w[2]), 9: _hexs(w[3]), 10: _hexs(w[5]), 11: _hexs(g[3]), 12: _hexs(g[5])})


def tassel_row(silk='red', bead='jade', knot='gold'):
    """main = silk; 8 = bead; 9 = knot / cord."""
    return row(ramp(SILKS[silk], spread=0.6, outline_dark=0.5),
               {8: _hexs(ramp(GEMS[bead])[3]), 9: SILKS[knot]})


def jewel_row(metal='brass', gem='jade'):
    """Hairpins, earrings, guan crown: main = metal, 8 = gem, 9 = pin metal."""
    return row(ramp(HILT_METALS[metal], spread=0.7), {8: _hexs(ramp(GEMS[gem])[3]), 9: _hexs(ramp(HILT_METALS[metal])[4])})


def bead_row(material='sandalwood', accent='ruby'):
    """Prayer beads: main = beads, 8 = guru bead, 9 = cord / gold."""
    return row(ramp(BEADS[material], spread=0.7, outline_dark=0.5), {8: _hexs(ramp(GEMS[accent])[3]), 9: '#c49a3e'})


def cap_row(cap='black_cap', trim='brass'):
    """Caps and hats: main = cloth/straw, 8 = trim band / rim, 9 = pin metal."""
    return row(ramp(CAPS[cap], spread=0.6), {8: _hexs(ramp(HILT_METALS[trim])[3]), 9: _hexs(ramp(HILT_METALS[trim])[4])})


def flower_row(petal='rose_dye', centre='golden'):
    """Flowers, bows, scarves: main = petal/cloth, 8 = flower centre / knot."""
    base = HAIR[petal] if petal in HAIR else SILKS[petal]
    return row(ramp(base, spread=0.6), {8: HAIR.get(centre, '#d4ad4a')})


def gear_row(base='brown', strap='black', brass='brass'):
    """Gourd / satchel / scroll case: main = body, 8 = cork / strap / end caps, 9 = cord / buckle."""
    return row(ramp(LEATHERS[base], spread=0.6), {8: _hexs(ramp(LEATHERS[strap])[3]), 9: _hexs(ramp(HILT_METALS[brass])[4])})


def mark_row(paint='war_red', cloth='soot', bandage='white_paint'):
    """Face marks: 8 = paint / scar, 9 = eyepatch cloth, 10 = bandage."""
    return row(ramp(MARK_COLS[paint]), {8: MARK_COLS[paint], 9: MARK_COLS[cloth], 10: MARK_COLS[bandage]})


def skin_row(skin, eye='dark', hair='black'):
    sk = ramp(SKIN[skin], spread=0.45, outline_dark=0.42)
    lips = ramp(SKIN[skin], spread=0.45)[2]
    lip = '#%02x%02x%02x' % (min(255, lips[0] + 30), max(0, lips[1] - 20), max(0, lips[2] - 15))
    blush = '#%02x%02x%02x' % (min(255, sk[4][0] + 10), max(0, sk[4][1] - 25), max(0, sk[4][2] - 20))
    hr = ramp(HAIR[hair])
    return row(sk, {8: '#1b1418', 9: '#f4efe6', 10: lip, 11: blush,
                    12: '#%02x%02x%02x' % hr[3][:3], 13: '#%02x%02x%02x' % hr[1][:3],
                    14: EYES[eye], 15: '#fffaf0'})


def hair_row(hair, tie='red', pin='wood'):
    return row(ramp(HAIR[hair], spread=0.9, outline_dark=0.5), {8: TIES[tie], 9: PINS[pin]})


def cloth_row(cloth, trim=None):
    """Slot 8 = collar trim. Default: a deep fold of the cloth itself; pass a
    CLOTH key for a contrasting band."""
    main = ramp(CLOTH[cloth], spread=0.5)
    tr = ramp(CLOTH[trim])[3] if trim else main[1]
    return row(main, {8: '#%02x%02x%02x' % tr[:3], 9: '#%02x%02x%02x' % main[2][:3]})


def shoe_row(shoe):
    return row(ramp(SHOES[shoe], spread=0.6))


def stubble_row(skin, hair):
    a = np.array(_hex(SKIN[skin])); b = np.array(_hex(HAIR[hair]))
    mix = tuple(a * 0.62 + b * 0.38)
    return row(ramp(mix, spread=0.45, outline_dark=0.42), {8: '#b4675a'})


# ------------------------------------------------------- rule-breaking ramps

def fire_ramp():
    """The talk's fire trick: the order is broken so shadow pixels are the
    brightest, which reads as glowing from inside."""
    return [(90, 20, 10), (255, 246, 190), (255, 214, 96), (247, 160, 52), (214, 90, 34), (150, 44, 26), (255, 255, 230)]


def glow_row(main, glow, fixed=None):
    """Row plus a parallel glow list (0..255 per slot) for emission."""
    r = row(main, fixed)
    g = [0] * 16
    for i in range(1, 8):
        g[i] = glow
    return r, g


BEAST_ASPECTS = {   # body, belly, stripes, horns, organics(eye, slit, tongue, fang), glow on body, glow on eyes
    'natural':  ('#6b7a3c', '#d8c68c', '#3f4a22', '#d9cdb0', ('#e8c23a', '#1a1208', '#b0303a', '#f4efe0'), 0, 120),
    'darkness': ('#24222c', '#3a3644', '#141218', '#4a4656', ('#b8f0ff', '#ffffff', '#5a2a40', '#c8c4d0'), 0, 255),
    'vampire':  ('#c9c2c4', '#e8e0dc', '#8a2030', '#3a2a2e', ('#ff3a3a', '#300008', '#7a0f1c', '#ffffff'), 0, 220),
    'jade':     ('#5fae86', '#c9ead2', '#2f7a5a', '#e6f2d8', ('#e8fff0', '#2f7a5a', '#5fae86', '#e6f2d8'), 40, 160),
    'golden':   ('#d6a63a', '#f2dc8a', '#9a6a1a', '#fff0b0', ('#3a2a10', '#000000', '#b0303a', '#fffbe8'), 0, 60),
    'burning':  (None, '#ffd060', '#7a1a0a', '#2a1a14', ('#fffbe0', '#ff8020', '#ffd060', '#fff0c0'), 200, 255),
    # more natural hides, so ordinary beasts aren't all green
    'natural_brown': ('#7a5a36', '#d8c08a', '#3e2a18', '#d9cdb0', ('#e8c23a', '#1a1208', '#b0303a', '#f4efe0'), 0, 120),
    'natural_black': ('#2c2c30', '#8a8a86', '#e8e4d8', '#c8c2b0', ('#d8d0a0', '#1a1208', '#b0303a', '#f4efe0'), 0, 120),
    'natural_red':   ('#a8402a', '#e8c090', '#2a1a14', '#d9cdb0', ('#f0e050', '#1a1208', '#7a1020', '#f4efe0'), 0, 120),
    'natural_slate': ('#4a5a6a', '#c0c8c0', '#22303a', '#d0d4d0', ('#e8a03a', '#1a1208', '#b0303a', '#f4efe0'), 0, 120),
    # materials from elements, aspects and coverings (great-beasts.md: one material wins)
    'frost':    ('#a9cfe6', '#e8f6ff', '#6e9fc4', '#f0faff', ('#e8ffff', '#2a6a9a', '#4a6a8a', '#ffffff'), 30, 200),
    'bronze':   ('#9a6a32', '#c9a060', '#5e3c1a', '#e0c080', ('#f0d070', '#2a1a08', '#7a2a2a', '#f4e8c8'), 0, 120),
    'stone':    ('#8a857a', '#b5ae9e', '#5a564e', '#c8c2b2', ('#d8c890', '#2a2620', '#6a3a3a', '#e8e2d2'), 0, 80),
    'thicket':  ('#4f6a2e', '#a3a060', '#2e3f1a', '#8a6a3a', ('#f0e050', '#1a1a08', '#8a3a2a', '#e8e0c0'), 0, 120),
    'plague':   ('#7f8a3e', '#c2b86a', '#4a3f1e', '#d2c8a0', ('#f0f050', '#3a2a08', '#7a5a20', '#d8d0a0'), 0, 150),
    'mist':     ('#b8bcc4', '#e4e6ea', '#8a90a0', '#f0f0f4', ('#e8f0ff', '#6a7a9a', '#8a7a8a', '#ffffff'), 40, 180),
    'thunder':  ('#e8e8f0', '#fff8d0', '#6a6aa0', '#fff0a0', ('#fffbb0', '#ffffff', '#a06aa0', '#ffffff'), 30, 255),
    'ink':      ('#141418', '#3a3a42', '#000000', '#2a2a30', ('#e8e8e8', '#000000', '#5a1a2a', '#e8e8e8'), 0, 200),
    'bone':     ('#d8d0b8', '#ece4cc', '#a89a7a', '#f4eee0', ('#3a2a18', '#000000', '#7a3030', '#fff8e8'), 0, 60),
    'ghost':    ('#b8d0f0', '#e0ecff', '#8aa8d8', '#f0f6ff', ('#ffffff', '#8ab0ff', '#a0b8e0', '#ffffff'), 120, 255),
    'thousand_eye': ('#b0806e', '#e2c2b0', '#6e4038', '#e8dcc8', ('#e8c23a', '#1a1208', '#b0303a', '#f4efe0'), 0, 140),
}

# Eye styles. Eye art uses slot 8 iris, 9 slit, 12 round pupil, 13 facets, 14 shine, 3 lid;
# each style is a palette row that says which of those show and how they glow. The natural
# styles take the material's own eye colours; the elemental ones have their own, so any beast
# can roll them. Values: {slot: colour or 'iris'/'pupil'/'dark'}, glow per slot.
EYE_STYLES = {
    'slit':     ({8: 'iris', 9: 'pupil', 12: 'iris', 13: 'iris', 14: '#fffbe8'}, None),
    'round':    ({8: 'iris', 9: 'pupil', 12: 'pupil', 13: 'iris', 14: '#fffbe8'}, None),
    'compound': ({8: 'dark', 9: 'dark', 12: 'dark', 13: 'iris', 14: '#ffffff'}, {13: 'eye'}),
    'socket':   ({8: '#1a0e0c', 9: '#050304', 12: '#050304', 13: '#120a08', 14: '#1a0e0c'}, {}),
    'glow':     ({8: 'bright', 9: 'bright', 12: 'bright', 13: 'bright', 14: '#ffffff'}, {8: 255, 9: 255, 12: 255, 13: 255, 14: 255}),
    'fire':     ({8: '#ff7a1a', 9: '#fff0a0', 12: '#ffb040', 13: '#ff9a2a', 14: '#fff8d8'}, {8: 255, 9: 255, 12: 255, 13: 255, 14: 255}),
    'frost':    ({8: '#9ad8f8', 9: '#ffffff', 12: '#d8f4ff', 13: '#78c0ec', 14: '#ffffff'}, {8: 150, 9: 200, 12: 170, 13: 150, 14: 220}),
    'thunder':  ({8: '#f0e870', 9: '#ffffff', 12: '#fff6b0', 13: '#ffe040', 14: '#ffffff'}, {8: 255, 9: 255, 12: 255, 13: 255, 14: 255}),
    'mist':     ({8: '#c4c8d0', 9: '#dfe2e8', 12: '#d0d4da', 13: '#b4b8c0', 14: '#f4f6f8'}, {8: 50, 9: 60, 12: 60, 13: 50, 14: 80}),
    'jade':     ({8: '#5fd09a', 9: '#0e3a26', 12: '#0e3a26', 13: '#8af0c0', 14: '#e8fff0'}, {8: 90, 13: 120, 14: 120}),
    'ink':      ({8: '#08080a', 9: '#000000', 12: '#000000', 13: '#141418', 14: '#ffffff'}, {}),
    'plague':   ({8: '#c8d040', 9: '#2a1e08', 12: '#6a7020', 13: '#9aa030', 14: '#f0f4b0'}, {8: 110, 12: 60, 13: 90}),
}
NATURAL_EYES = ('slit', 'round', 'compound', 'socket', 'glow')


def eye_row(org_row, org_glow, org, geye, style):
    slots, glow = EYE_STYLES[style]
    r, g = list(org_row), list(org_glow)
    iris, pupil = _hex(org[0]), _hex(org[1])
    named = {'iris': iris, 'pupil': pupil, 'dark': tuple(c * 0.3 for c in iris),
             'bright': tuple(min(1.0, c * 0.6 + 0.4) for c in iris)}
    for k, v in slots.items():
        c = named[v] if v in named else _hex(v)
        r[k] = (*[int(round(x * 255)) for x in c], 255)
    r[3] = (40, 24, 20, 255)   # the lid round each eye on an eye-covered hide
    if glow is None:           # natural colours keep the material's own eye glow
        g[9], g[12], g[13], g[14] = 0, (g[8] if style == 'slit' else 0), g[8], 0   # pupils never glow
    else:
        g = [0] * 16
        for k, v in glow.items():
            g[k] = geye if v == 'eye' else v
    return r, g


BEAST_FILL = {   # colour and glow a material has when it fills cracks
    'frost': ('#d8f4ff', 70), 'burning': ('fire', 255), 'golden': ('#ffcc44', 60), 'bronze': ('#d89a4a', 30),
    'jade': ('#7fe0b0', 60), 'thicket': ('#5f8a2a', 0), 'plague': ('#b8d040', 150), 'thunder': ('#eef2ff', 255),
    'ghost': ('#c8e0ff', 160), 'mist': ('#e4e6ea', 40), 'darkness': ('#121016', 0), 'ink': ('#050506', 0),
    'vampire': ('#b01828', 120),
}


def beast_rows(aspect):
    body, belly, stripes, horns, org, gbody, geye = BEAST_ASPECTS[aspect]
    out = {}
    if body is None:
        out['body'] = glow_row(fire_ramp(), gbody)
    else:
        out['body'] = glow_row(ramp(body, spread=0.6), gbody)
    out['belly'] = glow_row(ramp(belly, spread=0.5), gbody // 2)
    out['stripes'] = glow_row(ramp(stripes, spread=0.6), gbody)
    out['horns'] = glow_row(ramp(horns, spread=0.6), 0)
    r, g = glow_row(ramp('#000000'), 0, {8: org[0], 9: org[1], 10: org[2], 11: org[3]})
    g[8] = geye; g[9] = geye // 2
    out['organics'] = (r, g)
    for st in EYE_STYLES:
        out['eyes_' + st] = eye_row(r, g, org, geye, st)
    # how this material looks filling another hide's cracks (ice, lava, moss, gold...);
    # a material that doesn't fill uses its own darkest shades for its cracks
    fc, fg = BEAST_FILL.get(aspect, (None, 0))
    if fc is None:
        dark = _hex(body) if isinstance(body, str) else (0.3, 0.2, 0.2)
        out['fill'] = glow_row(ramp(tuple(c * 0.42 for c in dark), spread=0.5), 0)
    elif fc == 'fire':
        out['fill'] = glow_row(fire_ramp(), fg)
    else:
        out['fill'] = glow_row(ramp(fc, spread=0.45), fg)
    return out


def all_palettes():
    """Every named palette row: name -> (row, glow)."""
    P = {}
    for k in SKIN:
        for e in EYES:
            P[f'skin/{k}/{e}'] = (skin_row(k, e), [0] * 16)
    for k in HAIR:
        P[f'hair/{k}'] = (hair_row(k), [0] * 16)
        for s in SKIN:
            P[f'stubble/{s}/{k}'] = (stubble_row(s, k), [0] * 16)
    for k in CLOTH:
        P[f'cloth/{k}'] = (cloth_row(k), [0] * 16)
        P[f'cloth/{k}/trim_dark'] = (cloth_row(k, 'dark_cloth'), [0] * 16)
    for k in SHOES:
        P[f'shoes/{k}'] = (shoe_row(k), [0] * 16)
    for k in BLADE_MATS:
        P[f'blade/{k}'] = (blade_row(k), [0] * 16)
    for m in HILT_METALS:
        for w in WRAPS:
            P[f'hilt/{m}/{w}'] = (hilt_row(m, w), [0] * 16)
    for k in SILKS:
        P[f'tassel/{k}'] = (tassel_row(k), [0] * 16)
    for m in HILT_METALS:
        P[f'jewel/{m}'] = (jewel_row(m), [0] * 16)
    for k in BEADS:
        P[f'beads/{k}'] = (bead_row(k), [0] * 16)
    for k in CAPS:
        P[f'cap/{k}'] = (cap_row(k), [0] * 16)
    for k in list(SILKS) + list(HAIR_DYED):
        P[f'flower/{k}'] = (flower_row(k), [0] * 16)
    for k in LEATHERS:
        P[f'gear/{k}'] = (gear_row(k), [0] * 16)
    for k in MARK_COLS:
        P[f'mark/{k}'] = (mark_row(k), [0] * 16)
    for k in MATERIALS:
        P[f'material/{k}'] = (row(ramp(MATERIALS[k], spread=0.6)), [0] * 16)
    for a in BEAST_ASPECTS:
        for L, rg in beast_rows(a).items():
            P[f'beast/{a}/{L}'] = rg
    return P


def export(out_dir):
    import json, os
    from PIL import Image
    os.makedirs(out_dir, exist_ok=True)
    P = all_palettes()
    names = sorted(P)
    img = np.zeros((len(names), 16, 4), np.uint8)
    for i, n in enumerate(names):
        r, g = P[n]
        for k in range(16):
            img[i, k, :3] = r[k][:3]
            img[i, k, 3] = 255 - g[k]    # opaque = no glow; glow = (255 - alpha) / 255
    Image.fromarray(img).save(os.path.join(out_dir, 'palettes.png'))
    # an opaque swatch sheet for humans
    sw = img.copy(); sw[..., 3] = 255
    Image.fromarray(sw).resize((16 * 12, len(names) * 12), Image.NEAREST).save(os.path.join(out_dir, 'palettes_swatch.png'))
    json.dump(dict(slots=16, encoding='sprite grey value v -> slot v>>4; glow = (255 - palette alpha) / 255',
                   rows={n: i for i, n in enumerate(names)},
                   glow={n: P[n][1] for n in names if any(P[n][1])}), open(os.path.join(out_dir, 'palettes.json'), 'w'), indent=1)
    return len(names)
