"""Phone-sized review boards. Run from the repository root: python docs/art/ape/review.py"""
import os, sys

import numpy as np
from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from ape import paint as P  # noqa: E402


def font(size, bold=True):
    try:
        return ImageFont.truetype(f'/usr/share/fonts/truetype/dejavu/DejaVuSans{"-Bold" if bold else ""}.ttf', size)
    except OSError:
        return ImageFont.load_default(size)


def board(path, title, sections, cols, cell):
    cw, ch = cell
    height = 90 + sum(60 + ch * ((len(c) + cols - 1) // cols) for _, c in sections)
    out = Image.new('RGB', (cw * cols, height), (49, 57, 63))
    d = ImageDraw.Draw(out)
    d.text((22, 20), title, font=font(40), fill=(242, 236, 220))
    y = 90
    for heading, cells in sections:
        d.line((0, y, cw * cols, y), fill=(90, 100, 106), width=3)
        d.text((22, y + 14), heading, font=font(30), fill=(226, 190, 110))
        y += 60
        for i, (label, im) in enumerate(cells):
            x0, y0 = (i % cols) * cw, y + (i // cols) * ch
            im = im.crop(im.getbbox())
            k = max(1, min((cw - 10) // im.width, (ch - 40) // im.height))
            im = im.resize((im.width * k, im.height * k), Image.NEAREST)
            out.paste(im, (x0 + (cw - im.width) // 2, y0 + ch - 40 - im.height), im)
            d.text((x0 + cw // 2, y0 + ch - 20), label, font=font(22, False), fill=(190, 196, 196), anchor='mm')
        y += ch * ((len(cells) + cols - 1) // cols)
    out.save(path)


def full(facing='battle', **kw):
    return Image.fromarray(P.render(P.spec(**kw), facing), 'RGBA')


def head(**kw):
    """Head and shoulders only, so faces are big enough to compare."""
    from ape.anatomy import build
    from tortoise.engine import S3
    s = P.spec(**kw)
    cam = S3.Camera(*P.SIZE, P.PIVOT, yaw=0, pitch=24, scale=P.SCALE, ss=1)
    x, y = (cam.to_cam(build(s)['head'].c)[:2] * [P.SCALE, -P.SCALE] + np.array(P.PIVOT)).astype(int)
    return Image.fromarray(P.render(s, 'down'), 'RGBA').crop((x - 44, y - 58, x + 44, y + 44))


def main():
    out = os.path.join(HERE, 'review')
    os.makedirs(out, exist_ok=True)
    for old in os.listdir(out):
        os.remove(os.path.join(out, old))
    label = lambda s: s.replace('_', ' ')
    rng = np.random.default_rng(23)          # rolls are shown as they come out
    natural = [('', Image.fromarray(P.render(P.roll(rng)), 'RGBA')) for _ in range(8)]
    wild = [('', Image.fromarray(P.render(P.roll(rng, True)), 'RGBA')) for _ in range(12)]
    board(os.path.join(out, 'random.png'), 'NEW MONKEYS', [('Natural', natural), ('Supernatural', wild)], 2, (540, 480))
    gem = lambda g: full(materials={'coat': g, 'skin': 'gold'} if g == 'emerald' else {'coat': g})
    board(os.path.join(out, 'fixes.png'), 'YOUR NOTES', [
        ('Gems lit like the Ruby', [(label(g), gem(g)) for g in ('ruby', 'sapphire', 'amethyst', 'jade', 'emerald', 'diamond')]),
        ('Living Ink drips', [('ink fur', full(materials={'coat': 'living_ink'})), ('in a stance', full(materials={'coat': 'living_ink', 'skin': 'living_ink'}, stance='guard'))]),
        ('Gi wrinkles and bigger gloves', [('gi', full(outfit='gi', stance='guard')), ('gloves', full(gloves='boxing', stance='guard', outfit='gi', gi='black_cloth'))])],
        2, (540, 440))
    board(os.path.join(out, 'head.png'), 'MORE FOR THE HEAD', [
        ('Eyebrows', [(label(n), head(brows=n, mane='white')) for n in P.LAYERS['brows'][1:]]),
        ('Hair', [(label(n), head(hair=n, mane='black')) for n in ('topknot', 'long_mane', 'wild', 'spikes')]),
        ('Horns and hats', [(label(n), head(horns=n)) for n in ('single', 'ram', 'antlers')]
                           + [(label(n), head(headwear=n)) for n in ('bamboo_hat', 'king_plumes', 'lotus', 'crystal_crown')])], 3, (360, 340))
    board(os.path.join(out, 'body.png'), 'MORE FOR BACK AND BODY', [
        ('Back', [(label(n), full(back=n)) for n in P.LAYERS['back'][1:]]),
        ('Fur spikes', [(label(n), full(tufts=n, mane='white')) for n in P.LAYERS['tufts'][1:]]),
        ('Clothes', [('monk robe', full(outfit='monk_robe', gi='saffron', stance='guard')), ('tiger kilt', full(waist='tiger_kilt', stance='guard'))]),
        ('Auras', [('cloud', full(aura='cloud')), ('spirit orbs', full(aura='spirit_orbs'))])], 2, (540, 480))
    kinds = [('Fire', dict(aura='flame_mane')), ('Crystals', dict(back='crystals')), ('Mushrooms', dict(back='mushrooms')),
             ('Quills', dict(back='quills')), ('War flags', dict(back='banners')), ('Stone', dict(growth='stone'))]
    board(os.path.join(out, 'back.png'), 'BACK PIECES, REBUILT',
          [(n, [('facing you', full(**kw)), ('side', full('left', **kw)), ('from behind', full('up', **kw))]) for n, kw in kinds], 3, (360, 400))
    face = lambda key, names: [(label(n), head(**{key: n}, **({'mane': 'white'} if key in ('cheek_fur', 'hair') else {}))) for n in names]
    board(os.path.join(out, 'face.png'), 'FACE ACCESSORIES', [
        ('Put together', [(n, head(**kw)) for n, kw in (('cool', dict(eyewear='sunglasses', mouth='grass_stalk', outfit='vest', gi='black_cloth')),
                                               ('old master', dict(eyewear='spectacles', mouth='pipe', cheek_fur='muttonchops', brows='long', mane='white')),
                                               ('brawler', dict(marks='scar', mouth='tusks', jewellery='nose_ring', gloves='wraps', stance='guard')))]),
        ('Cheek fur and forelocks', face('cheek_fur', P.LAYERS['cheek_fur'][1:]) + face('hair', ('forelock', 'bangs'))),
        ('In the mouth', face('mouth', P.LAYERS['mouth'][1:])),
        ('Eyes and jewels', face('eyewear', P.LAYERS['eyewear'][1:]) + face('jewellery', P.LAYERS['jewellery'][1:])),
        ('Marks and paint', face('marks', P.LAYERS['marks'][1:]))], 3, (360, 340))


if __name__ == '__main__':
    main()
