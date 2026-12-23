"""Preview boards. Run from the repository root:
python docs/art/crane/boards.py             (writes docs/art/crane/review/)"""
import os, sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from crane import paint as P  # noqa: E402

BG, INK, MUTED = (49, 57, 63), (242, 236, 220), (190, 196, 196)


def font(size):
    try:
        return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', size)
    except OSError:
        return ImageFont.load_default(size)


def full(facing='battle', **kw):
    im = Image.fromarray(P.render(P.spec(**kw), facing), 'RGBA')
    return im.crop(im.getbbox())


def board(name, title, cells, cols, scale=2):
    """One scale for every cell, so sizes stay honest; feet sit on a shared line."""
    cw = max(im.width for _, im in cells) * scale + 30
    ch = max(im.height for _, im in cells) * scale + 66
    out = Image.new('RGB', (cw * cols, 80 + ch * ((len(cells) + cols - 1) // cols)), BG)
    d = ImageDraw.Draw(out)
    d.text((24, 20), title, font=font(38), fill=INK)
    for i, (label, im) in enumerate(cells):
        x, y = (i % cols) * cw, 80 + (i // cols) * ch
        big = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        out.paste(big, (x + (cw - big.width) // 2, y + ch - 52 - big.height), big)
        d.text((x + cw // 2, y + ch - 26), label, font=font(24), fill=MUTED, anchor='mm')
    out.save(os.path.join(HERE, 'review', name + '.png'))


NAMES = {'red_crowned': 'red-crowned (sacred)', 'sarus': 'sarus', 'grey_crowned': 'grey crowned', 'demoiselle': 'demoiselle', 'black_necked': 'black-necked'}
_all = lambda m: {k: m for k in ('body', 'covert', 'flight', 'tail')}

DRESSED = [
    ('Sacred Crane of the Summit', dict(aura='halo', tail='phoenix', crest='lotus', neck='torque', stance='display')),
    ('Immortal\'s mount', dict(back='saddle', aura='cloud', neck='bell', guards='bands')),
    ('Scripture keeper', dict(back='sutras', neck='beads', build='elder', guards='wraps', crest='quill_crest')),
    ('War crane', dict(build='war_crane', beak='serrated', wings='blade', guards='greaves', back='banners', stance='guard')),
    ('Incense bearer', dict(species='demoiselle', back='censer', neck='scarf', cloth='saffron', stance='one_leg')),
    ('Escaped from the pit', dict(species='black_necked', wings='ragged', guards='shackles', beak='hooked', crest='talisman', stance='guard')),
    ('Two-headed omen', dict(neck_shape='twin', eyes='ruby', eye_style='glow', stance='display')),
    ('Jade antlered', dict(crest='antlers', materials=_all('jade'), pattern='clouds', marks_colour='gold', wings='cloud_sleeve', stance='display')),
    ('Living fire', dict(materials=_all('living_flame'), tail='phoenix', stance='display')),
    ('Four-winged storm', dict(wings='four', materials=_all('thunder'), stance='display')),
    ('Pearl chaser', dict(species='grey_crowned', aura='pearl', stance='one_leg')),
    ('Coiled serpent-crane', dict(neck_shape='coiled', beak='needle', materials=_all('living_darkness'), eyes='topaz', eye_style='glow', aura='orbs')),
]


def main():
    os.makedirs(os.path.join(HERE, 'review'), exist_ok=True)
    board('species', 'FIVE CRANES', [(NAMES[s], full(species=s)) for s in P.NATURE]
          + [(NAMES[s] + ', wings open', full(species=s, stance='display')) for s in P.NATURE], 5)
    board('dressed', 'DRESSED AND STRANGE', [(n, full(**kw)) for n, kw in DRESSED], 4)
    mats = ('ruby', 'jade', 'gold', 'sapphire', 'obsidian', 'living_flame', 'thunder', 'ice', 'mist', 'living_darkness', 'stone', 'living_bone')
    mats = [m for m in mats if m in P.universal()]
    board('materials', 'UNIVERSAL MATERIALS', [(m.replace('_', ' '), full(materials=_all(m), stance='display')) for m in mats], 4)
    board('patterns', 'PATTERNS KEPT ON RUBY', [(p, full(materials=_all('ruby'), pattern=p, stance='display')) for p in P.PATTERNS], 4)
    eyes = ('round', 'slit', 'fierce', 'ringed', 'glow', 'bead')
    from tiger.eyes import SPIRIT
    cells = []
    for e in (*eyes, *SPIRIT[:6]):
        im = Image.fromarray(P.render(P.spec(eye_style=e, eyes='gold'), 'left'), 'RGBA')
        im = im.crop(im.getbbox())
        cells.append((e.replace('_', ' '), im.crop((0, 0, 80, 70))))
    board('eyes', 'EYE STYLES', cells, 6, scale=5)
    rng = np.random.default_rng(5)
    rolls = [(f'natural {i + 1}', full(**P.roll(rng))) for i in range(5)] + [(f'supernatural {i + 1}', full(**P.roll(rng, True))) for i in range(5)]
    board('random', 'TEN RANDOM CRANES', rolls, 5)


if __name__ == '__main__':
    main()
