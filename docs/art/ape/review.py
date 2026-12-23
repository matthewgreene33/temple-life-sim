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
    return Image.fromarray(P.render(s, 'down'), 'RGBA').crop((x - 44, y - 58, x + 44, y + 40))


def main():
    out = os.path.join(HERE, 'review')
    os.makedirs(out, exist_ok=True)
    for old in os.listdir(out):
        os.remove(os.path.join(out, old))
    label = lambda s: s.replace('_', ' ')
    rng = np.random.default_rng(7)          # rolls are shown as they come out
    natural = [('', Image.fromarray(P.render(P.roll(rng)), 'RGBA')) for _ in range(8)]
    wild = [('', Image.fromarray(P.render(P.roll(rng, True)), 'RGBA')) for _ in range(8)]
    board(os.path.join(out, 'random.png'), 'RANDOM MONKEYS', [('Natural', natural), ('Supernatural', wild)], 2, (540, 440))
    board(os.path.join(out, 'wear.png'), 'NEW GEAR', [
        ('Gi', [('white', full(outfit='gi', stance='guard')), ('red', full(outfit='gi', gi='red_cloth', stance='guard'))]),
        ('Boxing gloves', [('gloves', full(gloves='boxing', stance='guard')),
                           ('gloves and gi', full(gloves='boxing', outfit='gi', gi='black_cloth', stance='guard', glove='blue_cloth'))]),
        ('Beads', [('mala', full(neck='beads')), ('mala over a gi', full(neck='beads', outfit='gi', gi='gold_cloth'))])], 2, (540, 440))
    mats = lambda **m: full(materials=m)
    board(os.path.join(out, 'two_materials.png'), 'FUR AND SKIN, SEPARATELY', [
        ('Colours', [('white fur, red skin', full(coat='white', skin='red')), ('azure fur, pale skin', full(coat='azure', skin='pale'))]),
        ('Materials', [('ruby fur', mats(coat='ruby')), ('ruby skin', mats(skin='ruby')),
                       ('jade fur, gold skin', mats(coat='jade', skin='gold')), ('ink fur, jade skin', mats(coat='living_ink', skin='jade'))])], 2, (540, 440))
    board(os.path.join(out, 'layers.png'), 'THE SPLIT LAYERS', [
        ('Body shape, from the side (arms stay the same)', [(label(n), full('left', body=n)) for n in P.LAYERS['body']]),
        ('Face', [(label(n), head(head=n)) for n in P.LAYERS['head']]),
        ('Ears', [(n, head(ears=n)) for n in P.LAYERS['ears']]),
        ('Hair and whiskers', [('spikes', head(hair='spikes')), ('mohawk', head(hair='mohawk')), ('long beard', head(beard='long', mane='white')),
                               ('moustache', head(moustache='long', mane='white')), ('long brows', head(brows='long', mane='white'))])], 2, (540, 440))


if __name__ == '__main__':
    main()
