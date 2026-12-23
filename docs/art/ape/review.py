"""Phone-sized review boards. Run from the repository root: python docs/art/ape/review.py"""
import os, sys

from PIL import Image, ImageDraw, ImageFont

HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, HERE)
from ape import paint as P  # noqa: E402
from ape.anatomy import SUPERNATURAL  # noqa: E402


def font(size, bold=True):
    try:
        return ImageFont.truetype(f'/usr/share/fonts/truetype/dejavu/DejaVuSans{"-Bold" if bold else ""}.ttf', size)
    except OSError:
        return ImageFont.load_default(size)


def head_crop(rgba, s, facing='battle'):
    """The head and shoulders only, so head layers are big enough to compare."""
    from ape.anatomy import build
    import numpy as np
    from tortoise.engine import S3
    F = build(s)['head']
    cam = S3.Camera(*P.SIZE, P.PIVOT, yaw=P.FACINGS[facing], pitch=24, scale=P.SCALE, ss=1)
    cx, cy = cam.to_cam(F.c)[:2] * [P.SCALE, -P.SCALE] + np.array(P.PIVOT)
    x, y = int(cx), int(cy)
    return Image.fromarray(rgba, 'RGBA').crop((x - 44, y - 58, x + 44, y + 40))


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


def full(**kw):
    return Image.fromarray(P.render(P.spec(**kw)), 'RGBA')


def head(**kw):
    s = P.spec(**kw)
    return head_crop(P.render(s, 'down'), s, 'down')


def main():
    out = os.path.join(HERE, 'review')
    os.makedirs(out, exist_ok=True)
    label = lambda s: s.replace('_', ' ')
    nat = lambda layer: [n for n in P.LAYERS[layer] if n not in SUPERNATURAL.get(layer, ())]
    board(os.path.join(out, 'heads_eyes.png'), 'HEAD AND EYES', [
        ('Head', [(label(n), head(head=n)) for n in nat('head')]),
        ('Head, supernatural', [(label(n), head(head=n)) for n in SUPERNATURAL['head'] and ('demon', 'three_eyed', 'horn_crowned')]),
        ('Eyes', [(n, head(eyes=n)) for n in P.LAYERS['eyes']])], 3, (360, 360))
    board(os.path.join(out, 'body_arms.png'), 'BODY, ARMS, HANDS, LEGS', [
        ('Body shape', [(label(n), full(body=n)) for n in P.LAYERS['body']]),
        ('Arms', [(n, full(arms=n)) for n in P.LAYERS['arms']]),
        ('Hands', [(label(n), full(hands=n, stance='guard')) for n in P.LAYERS['hands']]),
        ('Legs, from the side', [(n, Image.fromarray(P.render(P.spec(legs=n, stance='guard'), 'left'), 'RGBA')) for n in P.LAYERS['legs']])], 2, (540, 420))
    acc = [('headband', full(headwear='headband')), ('circlet', full(headwear='circlet')), ('beads', full(neck='beads')),
           ('sash', full(waist='sash')), ('iron rings', full(wrists='iron_rings')),
           ('gourd', Image.fromarray(P.render(P.spec(back='gourd'), 'up'), 'RGBA')),
           ('staff', full(weapon='staff', stance='guard')), ('jian', full(weapon='jian', stance='guard'))]
    board(os.path.join(out, 'accessories.png'), 'ACCESSORIES', [('One per area', acc)], 2, (540, 500))
    mat = lambda m, **kw: (label(m), full(materials={'coat': m}, **kw))
    board(os.path.join(out, 'materials.png'), 'MATERIALS', [
        ('Real world', [mat(m) for m in ('stone_slab', 'bronze', 'jade', 'gold')]),
        ('Supernatural', [('living fire, sapphire eyes', full(materials={'coat': 'living_flame'}, eyes='sapphire', aura='flame_mane'))]
         + [mat(m) for m in ('living_ink', 'ghost', 'living_wood')])], 2, (540, 420))


if __name__ == '__main__':
    main()
