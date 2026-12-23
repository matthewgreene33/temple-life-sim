"""Preview boards. Run from the repository root:
python docs/art/tiger/boards.py             (writes docs/art/tiger/review/)
The old-versus-new board also needs the earlier Great Cat renders; pass their folder with --old."""
import argparse, os, sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from tiger import eyes, paint as P  # noqa: E402
from tiger.anatomy import NATURE  # noqa: E402

BG, INK, MUTED, GOLD = (49, 57, 63), (242, 236, 220), (190, 196, 196), (226, 190, 110)


def font(size):
    try:
        return ImageFont.truetype('/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf', size)
    except OSError:
        return ImageFont.load_default(size)


def full(facing='battle', **kw):
    im = Image.fromarray(P.render(P.spec(**kw), facing), 'RGBA')
    return im.crop(im.getbbox())


def board(path, title, cells, cols, scale=3):
    """One scale for every cell, so sizes stay honest; feet sit on a shared line."""
    cw = max(im.width for _, im in cells) * scale + 36
    ch = max(im.height for _, im in cells) * scale + 70
    out = Image.new('RGB', (cw * cols, 90 + ch * ((len(cells) + cols - 1) // cols)), BG)
    d = ImageDraw.Draw(out)
    d.text((24, 22), title, font=font(40), fill=INK)
    for i, (label, im) in enumerate(cells):
        x, y = (i % cols) * cw, 90 + (i // cols) * ch
        big = im.resize((im.width * scale, im.height * scale), Image.NEAREST)
        out.paste(big, (x + (cw - big.width) // 2, y + ch - 56 - big.height), big)
        d.text((x + cw // 2, y + ch - 28), label, font=font(28), fill=MUTED, anchor='mm')
    out.save(path)


MIXED = [
    ('tiger + lion mane', dict(mane='lion')),
    ('white lion, tiger stripes', dict(species='lion', pattern='tiger', coat='white', belly='white')),
    ('cheetah, lion head', dict(species='cheetah', skull='lion', mane='king', mane_colour='black')),
    ('jaguar on cheetah legs', dict(species='jaguar', legs='cheetah')),
    ('bobcat-like', dict(species='cougar', skull='jaguar', ears='tufted', tail='bob', body='cheetah')),
    ('tiger, flowing mane', dict(legs='lion', tail='tufted', mane='flowing')),
]
DRESSED = [
    ('White Tiger of the West', dict(coat='white', belly='white', build='siberian', ruff='siberian', eyes='ice', marks='king', neck='bell', aura='cloud')),
    ('War mount', dict(build='war_beast', back='saddle', guards='bracers', fangs='saber', ruff='guardian', neck='torque', brow='circlet')),
    ('Old master', dict(back='sutras', neck='beads', guards='wraps', mane='sage', build='old_master', coat='maltese', stripes='ash')),
    ('Opera general', dict(back='banners', neck='scarf', marks='king', coat='golden', ruff='sumatran', cloth='blue_cloth')),
    ('The one that got away', dict(back='swords', guards='shackles', marks='scar', ears='torn', fangs='bared', coat='black', belly='smoke', stripes='crimson', eyes='ruby')),
    ('Demon of the pass', dict(coat='vermilion', back='flames', horns='demon', brow='third_eye', aura='orbs', tail='twin', eyes='topaz')),
    ('Jade antlers', dict(back='crystals', horns='antlers', aura='cloud', coat='white', belly='white', materials={'stripes': 'jade'})),
    ('Burning stripes', dict(materials={'stripes': 'living_flame'}, coat='black', belly='smoke', horns='jade_horn', aura='pearl')),
    ('Sealed', dict(coat='maltese', belly='smoke', brow='talisman', guards='shackles', neck='beads', eyes='blind', fangs='tusks')),
    ('Living fire lion', dict(species='lion', materials={'coat': 'living_flame'})),
    ('Thunder tiger', dict(materials={'coat': 'thunder'})),
    ('Pearl chaser', dict(aura='pearl', neck='beads')),
    ('Temple guardian lion', dict(species='lion', mane='curls', mane_colour='jade', neck='bell', back='saddle', coat='golden')),
    ('Lion king', dict(species='lion', mane='king', mane_colour='black', brow='circlet', guards='bracers', fangs='saber')),
    ('Night jaguar', dict(species='jaguar', coat='black', belly='smoke', eyes='topaz', back='swords', neck='torque')),
]


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument('--old', help='folder holding the earlier cat renders tg_battle.png and tg_side.png')
    args = ap.parse_args()
    out = os.path.join(HERE, 'review')
    os.makedirs(out, exist_ok=True)
    cats = list(NATURE)
    board(os.path.join(out, 'cats.png'), 'FIVE CATS', [(n, full(species=n)) for n in cats] + [('lioness', full(species='lion', mane='none'))], 3)
    board(os.path.join(out, 'mixed.png'), 'PARTS MIXED ACROSS CATS', [(n, full(**kw)) for n, kw in MIXED], 3)
    ruby = {'coat': 'ruby'}
    board(os.path.join(out, 'ruby.png'), 'RUBY, PATTERN KEPT', [(n, full(species=n, pattern=p, materials=ruby)) for n, p in
          (('tiger', 'tiger'), ('lion', 'tiger'), ('jaguar', 'rosettes'), ('cheetah', 'spots'), ('cougar', 'clouded'))]
          + [('gold stripes', full(materials=ruby, stripes='gold'))], 3)
    board(os.path.join(out, 'materials.png'), 'EVERY UNIVERSAL MATERIAL', [(m.replace('_', ' '), full(materials={'coat': m})) for m in P.universal()], 6, scale=2)
    board(os.path.join(out, 'eyes.png'), 'EYE STYLES', [(n.replace('_', ' '), full(eye_style=n, eyes='gold' if n in eyes.NATURAL else 'amber')) for n in eyes.STYLES], 6, scale=2)
    board(os.path.join(out, 'dressed.png'), 'DRESSED', [(n, full(**kw)) for n, kw in DRESSED], 3)
    rng = np.random.default_rng(8)
    rolls = [(f'natural {i + 1}', full(**_kw(P.roll(rng)))) for i in range(6)]
    rolls += [(f'supernatural {i + 1}', full(**_kw(P.roll(rng, True)))) for i in range(6)]
    board(os.path.join(out, 'random.png'), 'TWELVE RANDOM CATS', rolls, 3)
    if args.old:
        def old(n):
            im = Image.open(os.path.join(args.old, n)).convert('RGBA')
            im = im.crop(im.getbbox())
            return im
        board(os.path.join(out, 'before_after.png'), 'BEFORE AND AFTER (same pixel scale)',
              [('before', old('tg_battle.png')), ('after', full()), ('before', old('tg_side.png')), ('after', full('left'))], 2, 4)


def _kw(s):
    return {k: v for k, v in s.items()}


if __name__ == '__main__':
    main()
