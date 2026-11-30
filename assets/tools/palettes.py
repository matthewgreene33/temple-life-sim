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
}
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
